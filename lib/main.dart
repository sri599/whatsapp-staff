import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/push_notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  await bootstrap(
    appTitle: 'Team Inbox',
    loginSubtitle: 'Sign in with your admin or staff account',
    roles: {'admin', 'staff'},
  );
  // After the first frame so the permission prompt never blocks the UI.
  try {
    await PushNotifications.instance.init();
  } catch (_) {}
}