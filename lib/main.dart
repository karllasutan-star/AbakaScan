import 'package:flutter/material.dart';

import 'app/app.dart';
import 'services/server_address_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const _AbakaScanBootstrap());
}

class _AbakaScanBootstrap extends StatefulWidget {
  const _AbakaScanBootstrap();

  @override
  State<_AbakaScanBootstrap> createState() => _AbakaScanBootstrapState();
}

class _AbakaScanBootstrapState extends State<_AbakaScanBootstrap> {
  late Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = ServerAddressStore.initialize();
  }

  void _retry() {
    setState(() {
      _initialization = ServerAddressStore.initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError) {
          return ValueListenableBuilder<int>(
            valueListenable: ServerAddressStore.revision,
            builder: (context, revision, _) {
              return AbakaScanApp(
                key: ValueKey<int>(revision),
                showLoginOnStartup: revision > 0,
              );
            },
          );
        }

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: snapshot.hasError
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Unable to load server settings. '
                              'Unlock your phone and try again.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _retry,
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                      : const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Loading AbakaScan...'),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
