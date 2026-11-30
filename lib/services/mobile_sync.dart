import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_services.dart';
import 'offline_mobile.dart';

class MobileSyncStatus {
  const MobileSyncStatus(this.message, {this.busy = false, this.pending});

  final String message;
  final bool busy;
  final int? pending;
}

/// Upload-only synchronization. The phone remains usable without the server.
/// The backend authenticates each upload and retains the original phone result.
class MobileSyncService {
  MobileSyncService({FlutterSecureStorage? storage, http.Client? client})
    : _storage = storage ?? const FlutterSecureStorage(),
      _client = client ?? http.Client();

  static const _tokenKey = 'abakascan_auth_token';
  static const _timeout = Duration(seconds: 30);
  final FlutterSecureStorage _storage;
  final http.Client _client;
  final status = ValueNotifier<MobileSyncStatus>(
    const MobileSyncStatus('Saved on this phone · Waiting to sync'),
  );
  bool _running = false;
  bool _disposed = false;

  void _setStatus(String message, {bool busy = false, int? pending}) {
    if (!_disposed) {
      status.value = MobileSyncStatus(message, busy: busy, pending: pending);
    }
  }

  Future<void> synchronize() async {
    final local = OfflineMobile.instance;
    final user = local.cachedUser;
    if (_disposed || _running || !OfflineMobile.enabled ||
        !local.unlocked.value || user == null || !user.isUser) {
      return;
    }

    final origin = ApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final version = local.workspaceVersion;
    final expectedOwner = '$origin|${user.id}';
    bool current() => !_disposed && local.unlocked.value &&
        identical(local.cachedUser, user) && local.workspaceVersion == version &&
        local.activeOrigin == origin &&
        ApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '') == origin;

    if (!current()) return;
    _running = true;
    int? pending;
    try {
      var queue = Map<String, dynamic>.from(
        await local.call('syncPending', {'expectedOwner': expectedOwner}) as Map,
      );
      if (!current()) return;
      pending = (queue['pending_count'] as num).toInt();
      if (pending == 0) {
        _setStatus('All saved phone analyses synced', pending: 0);
        return;
      }
      _setStatus('Syncing $pending phone analyses…', busy: true, pending: pending);

      final token = await _storage.read(key: _tokenKey);
      if (!current()) return;
      if (token == null || token.trim().isEmpty || token == 'offline-local') {
        _setStatus('Sign in again online to sync · $pending pending', pending: pending);
        return;
      }
      final headers = {'Authorization': 'Bearer ${token.trim()}', 'Accept': 'application/json'};

      // Deliberately bypass AuthService.getProfile(), which can use a cached
      // offline profile. Check the actual server identity before uploading.
      final profile = await _client.get(Uri.parse('$origin/profile'), headers: headers).timeout(_timeout);
      if (!current()) return;
      if (profile.statusCode == 401 || profile.statusCode == 403) {
        _setStatus('Sign in again online to sync · $pending pending', pending: pending);
        return;
      }
      if (profile.statusCode != 200) throw StateError('Server unavailable');
      final remote = jsonDecode(profile.body);
      if (remote is! Map ||
          remote['user_id'].toString() != user.id.toString() ||
          remote['role'].toString().toUpperCase() != 'USER') {
        _setStatus('Account mismatch · Sign in again before syncing', pending: pending);
        return;
      }

      String? recordError;
      final records = queue['records'] as List;
      for (final value in records) {
        if (!current()) return;
        final record = Map<String, dynamic>.from(value as Map);
        final localId = record['classification_id'].toString();
        final syncId = record['sync_id'].toString();
        try {
          final bytes = await local.call('syncImage', {
            'expectedOwner': expectedOwner, 'id': localId,
          }) as Uint8List;
          if (!current()) return;
          final request = http.MultipartRequest('POST', Uri.parse('$origin/classifications/mobile-sync'));
          request.headers.addAll(headers);
          request.fields['metadata'] = jsonEncode({
            'client_id': syncId,
            'predicted_grade': record['predicted_grade'],
            'confidence': record['confidence'],
            'grade_scores': record['grade_scores'],
            'model_name': record['model_name'],
            'created_at': record['created_at'],
          });
          request.files.add(http.MultipartFile.fromBytes('image', bytes, filename: 'mobile-image.jpg'));
          final response = await _client.send(request)
              .then((stream) => http.Response.fromStream(stream)).timeout(_timeout);
          if (!current()) return;
          if (response.statusCode == 401 || response.statusCode == 403) {
            _setStatus('Sign in again online to sync · $pending pending', pending: pending);
            return;
          }
          if (response.statusCode == 404 || response.statusCode == 405) {
            _setStatus('Backend sync update needed · $pending pending', pending: pending);
            return;
          }
          if ([400, 409, 413, 422].contains(response.statusCode)) {
            recordError = response.statusCode == 413
                ? 'An image exceeds the server upload limit'
                : 'A phone record needs review (HTTP ${response.statusCode})';
            continue; // Keep the failed record; allow other records to upload.
          }
          if (response.statusCode != 200) throw StateError('Upload unavailable');
          final acknowledgement = jsonDecode(response.body);
          if (acknowledgement is! Map || acknowledgement['client_id'] != syncId) {
            throw const FormatException('Invalid synchronization acknowledgement');
          }
          final serverId = acknowledgement['classification_id'];
          final deleted = acknowledgement['deleted'] == true;
          if (!deleted && (int.tryParse(serverId.toString()) ?? 0) <= 0) {
            throw const FormatException('Invalid server classification ID');
          }
          if (!current()) return;
          await local.call('syncAcknowledge', {
            'expectedOwner': expectedOwner,
            'id': localId,
            'syncId': syncId,
            'serverId': deleted ? 'deleted' : serverId.toString(),
          });
        } on PlatformException {
          if (!current()) return;
          recordError = 'A saved phone image could not be read';
        }
      }
      if (!current()) return;
      queue = Map<String, dynamic>.from(
        await local.call('syncPending', {'expectedOwner': expectedOwner}) as Map,
      );
      if (!current()) return;
      pending = (queue['pending_count'] as num).toInt();
      _setStatus(
        pending == 0 ? 'All saved phone analyses synced' :
            recordError != null ? '$recordError · $pending pending' :
            '$pending pending · Next sync shortly',
        pending: pending,
      );
    } on TimeoutException {
      if (current()) _setStatus('Server timed out · Saved on this phone', pending: pending);
    } on http.ClientException {
      if (current()) _setStatus('Server unreachable · Saved on this phone', pending: pending);
    } catch (_) {
      if (current()) _setStatus('Sync unavailable · Saved on this phone', pending: pending);
    } finally {
      _running = false;
      // Never leave a spinner running after an account, lock, or lifecycle change.
      if (!_disposed && status.value.busy) {
        _setStatus('Saved on this phone · Waiting to sync', pending: pending);
      }
    }
  }

  void dispose() {
    _disposed = true;
    _client.close();
    status.dispose();
  }
}
