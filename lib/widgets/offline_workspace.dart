import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_providers.dart';
import '../services/offline_mobile.dart';
import '../services/mobile_sync.dart';

class OfflineWorkspace extends StatefulWidget {
  const OfflineWorkspace({super.key, required this.child});

  final Widget child;

  @override
  State<OfflineWorkspace> createState() => _OfflineWorkspaceState();
}

class _OfflineWorkspaceState extends State<OfflineWorkspace>
    with WidgetsBindingObserver {
  final _sync = MobileSyncService();
  Timer? _syncTimer;
  bool _foreground = true;
  Object? _lastUser;
  String? _lastToken;

  @override
  void initState() {
    super.initState();
    if (OfflineMobile.enabled) {
      WidgetsBinding.instance.addObserver(this);
      OfflineMobile.instance.unlocked.addListener(_scheduleSync);
      OfflineMobile.instance.recordsChanged.addListener(_scheduleSync);
      _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) => _trySync());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    if (!identical(_lastUser, auth.currentUser) || _lastToken != auth.token) {
      _lastUser = auth.currentUser;
      _lastToken = auth.token;
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _trySync());
  }

  void _trySync() {
    if (!mounted || !_foreground || !OfflineMobile.enabled) return;
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated && auth.isUser && OfflineMobile.instance.unlocked.value) {
      unawaited(_sync.synchronize());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _scheduleSync();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    if (OfflineMobile.enabled) {
      WidgetsBinding.instance.removeObserver(this);
      OfflineMobile.instance.unlocked.removeListener(_scheduleSync);
      OfflineMobile.instance.recordsChanged.removeListener(_scheduleSync);
    }
    _sync.dispose();
    super.dispose();
  }

  bool _busy = false;
  String? _error;

  // Authentication is handled when the offline account is restored
  // or enrolled. Switching applications does not lock this session.

  Future<void> _unlock() async {
    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await OfflineMobile.instance.unlock();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unlock was cancelled or unavailable. Try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _logout() async {
    if (_busy) {
      return;
    }

    final auth = context.read<AuthProvider>();

    context.read<ImageSelectionProvider>().removeImage();
    context.read<ClassificationProvider>().reset();
    context.read<HistoryProvider>().reset();
    context.read<AdminProvider>().reset();

    await auth.logout();
  }

  Future<void> _checkModels() async {
    try {
      final report = await OfflineMobile.instance.selfTest();

      if (!mounted) {
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Offline model check'),
            content: SingleChildScrollView(
              child: SelectableText(report.toString()),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('Close'),
              ),
            ],
          );
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildLockedScreen(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: colors.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Unlock AbakaScan',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Use your phone screen lock to continue. '
                    'No Internet is needed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _unlock,
                    child: Text(_busy ? 'Unlocking…' : 'Unlock'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _logout,
                    child: const Text('Log out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspace(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Material(
          color: colors.primaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Row(
                children: [
                  Icon(
                    Icons.offline_bolt_outlined,
                    size: 16,
                    color: colors.onPrimaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ValueListenableBuilder<MobileSyncStatus>(
                      valueListenable: _sync.status,
                      builder: (context, sync, _) => Text(
                        sync.message,
                        style: TextStyle(
                          color: colors.onPrimaryContainer,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Check offline models',
                    visualDensity: VisualDensity.compact,
                    color: colors.onPrimaryContainer,
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    onPressed: _checkModels,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!OfflineMobile.enabled || !auth.isUser) {
      return widget.child;
    }

    return ValueListenableBuilder<bool>(
      valueListenable: OfflineMobile.instance.unlocked,
      builder: (context, unlocked, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(offstage: !unlocked, child: _buildWorkspace(context)),
            if (!unlocked) Positioned.fill(child: _buildLockedScreen(context)),
          ],
        );
      },
    );
  }
}
