import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api/client.dart';
import 'app.dart';
import 'auth/session.dart';
import 'chat/chat_controller.dart';
import 'update/app_update.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw under the status and navigation bars; the floating chrome pads itself with SafeArea.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      // Dark icons on the light ground.
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  final api = ApiClient();
  final session = Session(api)..boot();
  final updates = UpdateChecker()..check();
  runApp(AskMediApp(session: session, chat: ChatController(api), updates: updates));
}
