import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../providers/app_providers.dart';
import '../services/offline_mobile.dart';
import '../services/server_address_store.dart';

bool _accountRequestInProgress(AuthProvider auth) {
  return auth.status == AuthStatus.initial ||
      auth.sessionInitializing ||
      auth.loginLoading ||
      auth.registerLoading ||
      auth.verificationLoading ||
      auth.resendVerificationLoading ||
      auth.forgotPasswordLoading ||
      auth.resetPasswordLoading;
}

class ServerAddressAccess extends StatelessWidget {
  const ServerAddressAccess({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!ServerAddressStore.supported) {
      return child;
    }

    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        // Change servers only while signed out.
        if (auth.isAuthenticated) {
          return child;
        }

        final busy =
            _accountRequestInProgress(auth) ||
            OfflineMobile.instance.authenticating;

        return Column(
          children: [
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          ServerAddressStore.baseUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final overlay =
                                    navigatorKey.currentState?.overlay;

                                if (overlay == null) return;

                                await showDialog<void>(
                                  context: overlay.context,
                                  barrierDismissible: false,
                                  builder: (_) =>
                                      _ServerAddressDialog(authProvider: auth),
                                );
                              },
                        icon: const Icon(Icons.dns_outlined),
                        label: const Text('Server Address'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog({required this.authProvider});

  final AuthProvider authProvider;

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _addressController;

  bool _busy = false;
  bool _successfulTest = false;
  String? _message;

  @override
  void initState() {
    super.initState();

    _addressController = TextEditingController(
      text: ServerAddressStore.baseUrl,
    );
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  String? _validateAddress(String? value) {
    try {
      ServerAddressStore.normalize(value ?? '');
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  void _showMessage(String message, {bool success = false}) {
    if (!mounted) return;

    setState(() {
      _message = message;
      _successfulTest = success;
    });
  }

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;

    final address = ServerAddressStore.normalize(_addressController.text);

    setState(() {
      _busy = true;
      _message = null;
      _successfulTest = false;
    });

    final client = http.Client();

    try {
      // This request sends no login token or credentials.
      final response = await client
          .get(
            Uri.parse('$address/openapi.json'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        _showMessage(
          'The server responded with HTTP ${response.statusCode}. '
          'Check the base address.',
        );
        return;
      }

      final document = jsonDecode(response.body);
      final paths = document is Map ? document['paths'] : null;

      if (paths is! Map ||
          !paths.containsKey('/login') ||
          !paths.containsKey('/classifications')) {
        _showMessage(
          'The address is reachable, but the expected AbakaScan '
          'API endpoints were not found.',
        );
        return;
      }

      _showMessage(
        'Connection successful. You can save this address.',
        success: true,
      );
    } on TimeoutException {
      _showMessage(
        'The server did not respond within 10 seconds. '
        'Check the address, backend, and Wi-Fi connection.',
      );
    } on FormatException {
      _showMessage(
        'The address responded, but it did not return the expected '
        'API information.',
      );
    } catch (_) {
      _showMessage(
        'Unable to reach this server. Check that the backend is '
        'running and your phone can reach its address.',
      );
    } finally {
      client.close();

      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _saveAddress() async {
    if (!_formKey.currentState!.validate()) return;

    final address = ServerAddressStore.normalize(_addressController.text);

    if (address == ServerAddressStore.baseUrl) {
      Navigator.of(context).pop();
      return;
    }

    final auth = widget.authProvider;

    if (auth.isAuthenticated ||
        _accountRequestInProgress(auth) ||
        OfflineMobile.instance.authenticating) {
      _showMessage(
        'Sign out and finish any account or phone-unlock request first.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
      _successfulTest = false;
    });

    try {
      // Remove old authentication before activating another server.
      await auth.clearStoredSessionForServerChange();

      if (OfflineMobile.enabled) {
        // Clears the cached profile and locks the native workspace.
        // It does not invoke a classification-record deletion method.
        await OfflineMobile.instance.logout();
      }

      await ServerAddressStore.save(address);

      // Recreates the API client, services, providers, and navigation.
      ServerAddressStore.recreateAppClients();
    } on StateError catch (error) {
      _showMessage(error.message.toString());
    } catch (_) {
      _showMessage('Unable to save the server address. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Server Address'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enter the address of your AbakaScan backend. '
                    'For local use, your phone and laptop normally '
                    'need the same Wi-Fi network.',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _addressController,
                    enabled: !_busy,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    decoration: const InputDecoration(
                      labelText: 'Backend URL',
                      hintText: 'http://192.168.1.225:8000',
                      border: OutlineInputBorder(),
                    ),
                    validator: _validateAddress,
                    onChanged: (_) {
                      setState(() {
                        _message = null;
                        _successfulTest = false;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Use a server you trust. Changing the address '
                    'resets the stored sign-in session.',
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _message!,
                      style: TextStyle(
                        color: _successfulTest
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: _busy ? null : _testConnection,
            child: const Text('Test Connection'),
          ),
          FilledButton(
            onPressed: _busy ? null : _saveAddress,
            child: const Text('Save Address'),
          ),
        ],
      ),
    );
  }
}
