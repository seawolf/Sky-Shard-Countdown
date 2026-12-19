import 'package:material_ui/material_ui.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import 'home_screen.dart';
import 'notification_service.dart';
import 'settings_screen.dart' show getPersistentNotif, SettingsScreen;

// Background task name run by Workmanager (e.g. after boot).
const _taskReschedule = 'reschedule_notifications';

/// Top-level callback required by Workmanager — must be annotated.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    // Both tasks need timezone + notifications initialised.
    tz.initializeTimeZones();
    final tzInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    await initNotifications();

    if (taskName == _taskReschedule) {
      // Full refresh: reschedule reminders AND update persistent notification.
      final skipped = await loadSkippedShardDates();
      await scheduleShardNotifications(skippedShardDates: skipped);
      final persistent = await getPersistentNotif();
      if (persistent) await updatePersistentNotification(skippedShardDates: skipped);
    } else if (taskName == notificationRefreshTask) {
      // Lightweight refresh: only update the persistent notification text.
      // (Reminders don't need rescheduling — they are exact alarms unaffected
      // by label changes.)
      final skipped = await loadSkippedShardDates();
      final persistent = await getPersistentNotif();
      if (persistent) await updatePersistentNotification(skippedShardDates: skipped);
    }

    return true;
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialise timezone database
  tz.initializeTimeZones();
  final tzInfo = await FlutterTimezone.getLocalTimezone();
  tz.setLocalLocation(tz.getLocation(tzInfo.identifier));

  // Initialise notifications
  await initNotifications();

  // Request notification permission (Android 13+)
  await Permission.notification.request();

  // Initialise Workmanager for boot-triggered reschedule
  await Workmanager().initialize(callbackDispatcher);

  // Always keep a daily background refresh so notifications stay current
  // even if the user doesn't open the app for several days.
  await Workmanager().registerPeriodicTask(
    'daily_reschedule',
    _taskReschedule,
    frequency: const Duration(hours: 24),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );

  // Always reschedule on launch, honouring any persisted skips
  final skipped = await loadSkippedShardDates();
  await scheduleShardNotifications(skippedShardDates: skipped);

  // Refresh the persistent notification if the user has it enabled
  final persistent = await getPersistentNotif();
  if (persistent) await updatePersistentNotification(skippedShardDates: skipped);

  runApp(const SkyShardApp());
}

class SkyShardApp extends StatelessWidget {
  const SkyShardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sky Shard Countdown',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D1A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE53935),
          surface: Color(0xFF1A1A2E),
        ),
      ),
      initialRoute: '/',
      routes: {
        '/': (_) => const HomeScreen(),
        '/settings': (_) => const SettingsScreen(),
      },
    );
  }
}
