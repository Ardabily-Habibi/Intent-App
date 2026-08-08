import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'providers.dart';
import 'services/deep_link_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize DeepLinkService before runApp
  final deepLinkService = DeepLinkServiceImpl();
  await deepLinkService.init();

  runApp(
    ProviderScope(
      overrides: [
        // Override deepLinkServiceProvider with the initialized instance
        deepLinkServiceProvider.overrideWithValue(deepLinkService),
      ],
      child: const PosApp(),
    ),
  );
}
