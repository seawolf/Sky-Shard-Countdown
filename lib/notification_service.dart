import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';
import 'shard_calculator.dart';

// Task name used by Workmanager to trigger a lightweight persistent-notification
// refresh (no reminder reschedule). Public so callbackDispatcher can match it.
const notificationRefreshTask = 'refresh_persistent_notification';

// ─────────────────────────────────────────────────────────
// Skip persistence
// ─────────────────────────────────────────────────────────

const _kSkippedKey = 'skipped_shard_dates';

/// Loads persisted skipped-shard date keys, pruning any that are older than
/// today so stale entries don't accumulate across weeks.
Future<Set<String>> loadSkippedShardDates() async {
  final prefs  = await SharedPreferences.getInstance();
  final stored = prefs.getStringList(_kSkippedKey) ?? [];
  final today  = DateTime.now().toUtc();
  final cutoff = DateTime.utc(today.year, today.month, today.day).toIso8601String();
  final current = stored.where((k) => k.compareTo(cutoff) >= 0).toSet();
  if (current.length != stored.length) {
    await prefs.setStringList(_kSkippedKey, current.toList());
  }
  return current;
}

/// Persists the current set of skipped-shard date keys.
Future<void> saveSkippedShardDates(Set<String> skipped) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_kSkippedKey, skipped.toList());
}

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

// Well-known IDs — must not collide with the scheduled range starting at 0.
const _persistentId = 9000;
const _testId       = 9001;

// Called from background (Workmanager) — must be top-level.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {}

// Red cape (c4) for red shards; white cape (c11) for black shards.
String _shardLargeIcon(bool isRed) =>
    '@mipmap/ic_launcher_c${isRed ? 4 : 11}';

Future<void> initNotifications() async {
  const androidSettings = AndroidInitializationSettings('ic_launcher_white_fg');
  const initSettings = InitializationSettings(android: androidSettings);
  await flutterLocalNotificationsPlugin.initialize(
    settings: initSettings,
    onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
  );
}

// ─────────────────────────────────────────────────────────
// Scheduled reminders (1h + 5min before each shard)
// ─────────────────────────────────────────────────────────

/// Cancels all scheduled reminders and re-schedules for [daysAhead] days.
/// Does NOT touch the persistent notification — call
/// [updatePersistentNotification] separately if needed.
///
/// Pass [skippedShardDates] (a set of `info.date.toIso8601String()` keys) to
/// omit reminders for shards the user has ticked/skipped in the UI.
Future<void> scheduleShardNotifications({
  int daysAhead = 7,
  Set<String> skippedShardDates = const {},
}) async {
  // Cancel only the timed-reminder range, leaving the persistent one alone.
  // We cancel by ID range rather than cancelAll() so the persistent notif survives.
  for (int id = 0; id < 500; id++) {
    await flutterLocalNotificationsPlugin.cancel(id: id);
  }

  final now = DateTime.now().toUtc();
  int notifId = 0;

  for (int d = 0; d < daysAhead; d++) {
    final info = getShardInfo(now.add(Duration(days: d)));
    if (!info.hasShard) continue;
    if (skippedShardDates.contains(info.date.toIso8601String())) continue;

    for (final occ in info.occurrences) {
      if (occ.land.isBefore(now)) continue;

      final colour = info.isRed ? 'Red' : 'Black';
      final loc    = info.locationShort;

      // 1 hour before land
      final oneHourBefore = occ.land.subtract(const Duration(hours: 1));
      if (oneHourBefore.isAfter(now)) {
        await _scheduleReminder(
          id: notifId++,
          title: 'Hey SkyKid! Shard in 1 hour',
          body: 'A $colour shard lands in $loc in about 1 hour.',
          scheduledTime: oneHourBefore,
          isRed: info.isRed,
        );
      }

      // 5 minutes before land
      final fiveMinBefore = occ.land.subtract(const Duration(minutes: 5));
      if (fiveMinBefore.isAfter(now)) {
        await _scheduleReminder(
          id: notifId++,
          title: 'Hey SkyKid! Shard in 5 minutes',
          body: 'A $colour shard lands in $loc in about 5 minutes!',
          scheduledTime: fiveMinBefore,
          isRed: info.isRed,
        );
      }
    }
  }
}

Future<void> _scheduleReminder({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledTime,
  required bool isRed,
}) async {
  final tzTime = tz.TZDateTime.from(scheduledTime, tz.local);
  await flutterLocalNotificationsPlugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: tzTime,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        'shard_reminders',
        'Shard Reminders',
        channelDescription: 'Alerts 1 hour and 5 minutes before shards appear.',
        importance: Importance.high,
        priority: Priority.high,
        color: isRed ? const Color(0xFFE53935) : const Color(0xFF424242),
        enableLights: true,
        ledColor: isRed ? const Color(0xFFE53935) : const Color(0xFF424242),
        ledOnMs: 1000,
        ledOffMs: 500,
        largeIcon: DrawableResourceAndroidBitmap(_shardLargeIcon(isRed)),
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
  );
}

// ─────────────────────────────────────────────────────────
// Test notification — fires immediately with real shard data
// ─────────────────────────────────────────────────────────

/// Fires an instant test notification styled as a 5-minute warning,
/// using real data from the next upcoming shard occurrence.
Future<void> showTestNotification() async {
  final now      = DateTime.now().toUtc();
  final upcoming = getUpcomingOccurrences(now, count: 1);
  if (upcoming.isEmpty) return;

  final e      = upcoming.first;
  final colour = e.info.isRed ? 'Red' : 'Black';
  final place  = mapShortName[e.info.mapKey] ?? e.info.mapKey;
  final realm  = realmShortName[e.info.realm] ?? e.info.realm;
  final loc    = '$place, $realm';

  await flutterLocalNotificationsPlugin.show(
    id: _testId,
    title: 'Hey SkyKid! Shard in 5 minutes (Test)',
    body: 'A $colour shard lands in $loc in about 5 minutes!',
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        'shard_reminders',
        'Shard Reminders',
        channelDescription: 'Alerts 1 hour and 5 minutes before shards appear.',
        importance: Importance.high,
        priority: Priority.high,
        color: e.info.isRed ? const Color(0xFFE53935) : const Color(0xFF424242),
        enableLights: true,
        ledColor: e.info.isRed ? const Color(0xFFE53935) : const Color(0xFF424242),
        ledOnMs: 1000,
        ledOffMs: 500,
        largeIcon: DrawableResourceAndroidBitmap(_shardLargeIcon(e.info.isRed)),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────
// Persistent (ongoing) notification — always visible
// ─────────────────────────────────────────────────────────

/// Shows or refreshes the always-on notification with current shard info.
/// Content updates whenever the app opens or the daily Workmanager task runs.
/// Pass [skippedShardDates] to skip shards the user has dismissed in the UI.
Future<void> updatePersistentNotification({
  Set<String> skippedShardDates = const {},
}) async {
  final now      = DateTime.now().toUtc();
  final upcoming = getUpcomingOccurrences(now, count: 1, skippedShardDates: skippedShardDates);
  // If all shards in the next 14 days are skipped, leave the notification as-is.
  if (upcoming.isEmpty) return;

  final e          = upcoming.first;
  final colour     = e.info.isRed ? 'Red' : 'Black';
  final place      = mapShortName[e.info.mapKey] ?? e.info.mapKey;
  final realm      = realmShortName[e.info.realm] ?? e.info.realm;
  final shardColor = e.info.isRed ? const Color(0xFFE53935) : const Color(0xFF424242);

  final bool isActive = now.isAfter(e.occurrence.start) && now.isBefore(e.occurrence.end);

  final String title, body;
  if (isActive) {
    title = '$colour Shard ACTIVE — $place, $realm';
    body  = 'Ends ${_localTime(e.occurrence.end)}';
  } else {
    title = 'Next: $colour Shard — $place, $realm';
    body  = 'Lands ${_localDateTime(e.occurrence.land)} · Ends ${_localTime(e.occurrence.end)}';
  }

  await flutterLocalNotificationsPlugin.show(
    id: _persistentId,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        'shard_persistent',
        'Live Shard Info',
        channelDescription:
            'Always-visible notification showing the next shard time.',
        importance: Importance.low,   // silent — no sound or vibration
        priority: Priority.low,
        ongoing: true,                // can't be dismissed by swiping
        autoCancel: false,
        showWhen: false,
        color: shardColor,
        largeIcon: DrawableResourceAndroidBitmap(_shardLargeIcon(e.info.isRed)),
      ),
    ),
  );

  // Schedule a self-refresh at the nearest upcoming state transition so the
  // notification stays accurate without polling.
  await _scheduleNextNotificationRefresh(now, e.occurrence);
}

/// Schedules a one-off Workmanager task to re-run [updatePersistentNotification]
/// at whichever of these comes soonest:
///   • next local midnight  (so "Tomorrow" flips to "Today")
///   • [occ.start]          (so the notification switches to ACTIVE)
///   • [occ.end]            (so the notification advances to the next shard)
Future<void> _scheduleNextNotificationRefresh(
  DateTime now,
  ShardOccurrence occ,
) async {
  final localNow    = now.toLocal();
  final nextMidnight =
      DateTime(localNow.year, localNow.month, localNow.day + 1).toUtc();

  final candidates = <DateTime>[nextMidnight, occ.start, occ.end]
      .where((t) => t.isAfter(now))
      .toList()
    ..sort();

  if (candidates.isEmpty) return;

  await Workmanager().registerOneOffTask(
    'persistent_notif_refresh',       // unique name — replace if already queued
    notificationRefreshTask,
    initialDelay: candidates.first.difference(now),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );
}

/// Removes the persistent notification.
Future<void> cancelPersistentNotification() async {
  await flutterLocalNotificationsPlugin.cancel(id: _persistentId);
}

// ─────────────────────────────────────────────────────────
// Local time helpers (private to this file)
// ─────────────────────────────────────────────────────────

String _localTime(DateTime utc) {
  final t   = utc.toLocal();
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m   = t.minute.toString().padLeft(2, '0');
  return '$h12:$m ${t.hour >= 12 ? "PM" : "AM"}';
}

String _localDateTime(DateTime utc) {
  final t   = utc.toLocal();
  final now = DateTime.now();
  final diff = DateTime(t.year, t.month, t.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
  final time = _localTime(utc);
  if (diff == 0) return time;
  if (diff == 1) return 'Tomorrow $time';
  const dn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${dn[t.weekday - 1]} $time';
}
