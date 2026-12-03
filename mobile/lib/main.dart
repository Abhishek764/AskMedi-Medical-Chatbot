import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api/client.dart';
import 'app.dart';
import 'auth/session.dart';
import 'chat/chat_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw under the status and navigation bars; the glass chrome pads itself with SafeArea.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );

  final api = ApiClient();
  final session = Session(api)..boot();
  runApp(AskMediApp(session: session, chat: ChatController(api)));
}
