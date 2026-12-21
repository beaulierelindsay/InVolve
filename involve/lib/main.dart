import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'app_theme.dart';
import 'router.dart';
import 'services/preferences_store.dart';
import 'services/reminder_service.dart';
import 'services/saved_events_store.dart';
 
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await PreferencesStore.instance.load();
  await SavedEventsStore.instance.load();
  final openedFrom = await ReminderService.instance.init(
    onOpenEvent: (id) => router.push(eventLocation(id)),
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const InVolveApp());

  // A tapped reminder launched the app, so open its event. Going back from
  // there leads to the feed.
  if (openedFrom != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => router.go(eventLocation(openedFrom)));
  }
}
 
class InVolveApp extends StatelessWidget {
  const InVolveApp({super.key});
 
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'InVolve',
      theme: AppTheme.theme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
 