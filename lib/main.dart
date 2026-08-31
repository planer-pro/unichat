import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/app.dart';
import 'package:unichat/services/chat_storage_service.dart';
import 'package:unichat/services/conversation_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive storage (chat history survives restarts).
  await ChatStorageService.init();

  // Open the archived-conversations box used by the history drawer.
  await ConversationStorageService.init();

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
