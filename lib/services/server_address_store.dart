import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ServerAddressStore {
  ServerAddressStore._();

  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static const String _storageKey = 'abakascan_server_address_v1';

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static String _baseUrl = defaultBaseUrl;

  static String get baseUrl => _baseUrl;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    _baseUrl = normalize(defaultBaseUrl);

    if (!supported) return;

    final savedAddress = await _storage.read(key: _storageKey);

    if (savedAddress != null && savedAddress.trim().isNotEmpty) {
      _baseUrl = normalize(savedAddress);
    }
  }

  static String normalize(String input) {
    final value = input.trim();

    if (value.isEmpty) {
      throw const FormatException('Enter a server address.');
    }

    if (RegExp(r'\s').hasMatch(value)) {
      throw const FormatException('The address must not contain spaces.');
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      throw const FormatException(
        'Enter a complete address starting with http:// or https://.',
      );
    }

    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      throw const FormatException(
        'Use the server address without credentials, query parameters, or fragments.',
      );
    }

    if (uri.host == '0.0.0.0' || uri.host == '::') {
      throw const FormatException(
        'Use your laptop’s Wi-Fi address instead of 0.0.0.0.',
      );
    }

    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
      throw const FormatException('Enter a valid port number.');
    }

    var path = uri.path;

    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    if (path.endsWith('/docs') ||
        path.endsWith('/openapi.json') ||
        path.endsWith('/login')) {
      throw const FormatException(
        'Enter only the base address, without /docs, /openapi.json, or /login.',
      );
    }

    return uri.replace(path: path).toString();
  }

  static Future<void> save(String address) async {
    final normalized = normalize(address);

    await _storage.write(key: _storageKey, value: normalized);

    _baseUrl = normalized;
  }

  static void recreateAppClients() {
    revision.value++;
  }
}
