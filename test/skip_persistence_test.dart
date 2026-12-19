// Tests for the skip-persistence helpers in lib/notification_service.dart:
//   loadSkippedShardDates()  — reads from SharedPreferences, prunes past dates
//   saveSkippedShardDates()  — writes to SharedPreferences

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_shard_countdown/notification_service.dart';

// Key for midnight UTC [days] from today. Future keys survive the past-date
// pruning in loadSkippedShardDates(), so these tests don't expire over time.
String _keyInDays(int days) {
  final now = DateTime.now().toUtc();
  return DateTime.utc(now.year, now.month, now.day + days).toIso8601String();
}

void main() {
  // Reset SharedPreferences to a clean state before every test.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('saveSkippedShardDates / loadSkippedShardDates', () {
    test('round-trips an empty set', () async {
      await saveSkippedShardDates({});
      expect(await loadSkippedShardDates(), isEmpty);
    });

    test('round-trips a non-empty set', () async {
      final keys = {_keyInDays(1), _keyInDays(3)};
      await saveSkippedShardDates(keys);
      expect(await loadSkippedShardDates(), keys);
    });

    test('load from empty prefs returns empty set', () async {
      // No prior save — should return {} gracefully.
      expect(await loadSkippedShardDates(), isEmpty);
    });

    test('prunes keys strictly before today', () async {
      const pastKey = '2020-01-01T00:00:00.000Z';
      final now = DateTime.now().toUtc();
      final futureKey =
          DateTime.utc(now.year, now.month, now.day + 1).toIso8601String();

      await saveSkippedShardDates({pastKey, futureKey});
      final loaded = await loadSkippedShardDates();

      expect(loaded, contains(futureKey));
      expect(loaded, isNot(contains(pastKey)));
    });

    test('keeps keys for today', () async {
      final now = DateTime.now().toUtc();
      final todayKey =
          DateTime.utc(now.year, now.month, now.day).toIso8601String();

      await saveSkippedShardDates({todayKey});
      expect(await loadSkippedShardDates(), contains(todayKey));
    });

    test('pruning writes cleaned list back to prefs', () async {
      const pastKey = '2020-06-15T07:00:00.000Z';
      final now = DateTime.now().toUtc();
      final todayKey =
          DateTime.utc(now.year, now.month, now.day).toIso8601String();

      await saveSkippedShardDates({pastKey, todayKey});

      // First load triggers pruning.
      await loadSkippedShardDates();

      // Second load should also not contain the past key (verifies write-back).
      final second = await loadSkippedShardDates();
      expect(second, isNot(contains(pastKey)));
      expect(second, contains(todayKey));
    });

    test('overwrite replaces previous value', () async {
      final first = _keyInDays(1);
      final second = _keyInDays(2);
      await saveSkippedShardDates({first});
      await saveSkippedShardDates({second});
      final loaded = await loadSkippedShardDates();
      expect(loaded, {second});
      expect(loaded, isNot(contains(first)));
    });
  });
}
