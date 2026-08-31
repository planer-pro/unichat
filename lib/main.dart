import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/app.dart';
import 'package:unichat/services/chat_storage_service.dart';
import 'package:unichat/services/env_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load API keys from the bundled .env plus the user override file.
  await EnvService.init();

  // Initialize Hive storage (chat history survives restarts).
  await ChatStorageService.init();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(
    const ProviderScope(
      child: App(),
    ),
  );
}
