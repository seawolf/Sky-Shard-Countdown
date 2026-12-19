// Tests for lib/shard_calculator.dart
//
// Reference dates (all times UTC, PDT = UTC-7 in April):
//   Apr 1 2026 (Wed) — Red,   prairie,   group 2, hasShard=true
//   Apr 2 2026 (Thu) — Black, forest,    group 1, hasShard=true
//   Apr 3 2026 (Fri) — Red,   valley,    group 3, hasShard=true
//   Apr 5 2026 (Sun) — Red,   vault,     group 4, hasShard=true
//   Apr 6 2026 (Mon) — Black, prairie,   group 1, hasShard=FALSE (Mon in noShardWkDay)
//   Apr 7 2026 (Tue) — Red,   forest,    group 2, hasShard=FALSE (Tue in noShardWkDay)
//   Apr 8 2026 (Wed) — Black, valley,    group 0, hasShard=true
//  Apr 11 2026 (Sat) — Red,   wasteland, group 3, hasShard=FALSE (Sat in noShardWkDay)

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:sky_shard_countdown/shard_calculator.dart';

// Midday UTC on a given date — always within the LA day of that date.
DateTime _noon(int y, int m, int d) => DateTime.utc(y, m, d, 12);

void main() {
  setUpAll(tz.initializeTimeZones);

  // ─── Colour alternation ──────────────────────────────────────────────────

  group('colour', () {
    test('odd day-of-month is Red', () {
      expect(getShardInfo(_noon(2026, 4, 1)).isRed, isTrue);
      expect(getShardInfo(_noon(2026, 4, 5)).isRed, isTrue);
      expect(getShardInfo(_noon(2026, 4, 11)).isRed, isTrue);
    });

    test('even day-of-month is Black', () {
      expect(getShardInfo(_noon(2026, 4, 2)).isRed, isFalse);
      expect(getShardInfo(_noon(2026, 4, 8)).isRed, isFalse);
    });
  });

  // ─── Realm cycling ──────────────────────────────────────────────────────

  group('realm cycling — (dayOfMth-1) % 5', () {
    test('day 1 → prairie', () => expect(getShardInfo(_noon(2026, 4, 1)).realm, 'prairie'));
    test('day 2 → forest',  () => expect(getShardInfo(_noon(2026, 4, 2)).realm, 'forest'));
    test('day 3 → valley',  () => expect(getShardInfo(_noon(2026, 4, 3)).realm, 'valley'));
    test('day 4 → wasteland', () => expect(getShardInfo(_noon(2026, 4, 4)).realm, 'wasteland'));
    test('day 5 → vault',   () => expect(getShardInfo(_noon(2026, 4, 5)).realm, 'vault'));
    test('day 6 → prairie (wraps)', () => expect(getShardInfo(_noon(2026, 4, 6)).realm, 'prairie'));
  });

  // ─── hasShard / no-shard weekdays ────────────────────────────────────────

  group('hasShard', () {
    test('Apr 6 (Mon) Black group 1 noShardWkDay=[7,1] → false', () {
      expect(getShardInfo(_noon(2026, 4, 6)).hasShard, isFalse);
    });

    test('Apr 7 (Tue) Red group 2 noShardWkDay=[1,2] → false', () {
      expect(getShardInfo(_noon(2026, 4, 7)).hasShard, isFalse);
    });

    test('Apr 11 (Sat) Red group 3 noShardWkDay=[2,3] — wait, group 3 noShard=[2,3]', () {
      // day 11 odd → Red; infoIndex=((11-1)//2 % 3)+2=(5%3)+2=4 → group 4 noShard=[3,4]
      // Apr 11 = Saturday (6) → NOT in [3,4] → hasShard=true
      expect(getShardInfo(_noon(2026, 4, 11)).hasShard, isTrue);
    });

    test('Apr 8 (Wed) Black group 0 noShardWkDay=[6,7] → true', () {
      expect(getShardInfo(_noon(2026, 4, 8)).hasShard, isTrue);
    });

    test('Apr 1 (Wed) Red group 2 noShardWkDay=[1,2] → true', () {
      expect(getShardInfo(_noon(2026, 4, 1)).hasShard, isTrue);
    });
  });

  // ─── Map keys ───────────────────────────────────────────────────────────

  group('map key', () {
    test('Apr 1 (Red, prairie, group 2) → prairie.cave', () {
      expect(getShardInfo(_noon(2026, 4, 1)).mapKey, 'prairie.cave');
    });

    test('Apr 8 (Black, valley, group 0) → valley.rink', () {
      expect(getShardInfo(_noon(2026, 4, 8)).mapKey, 'valley.rink');
    });

    test('Apr 5 (Red, vault, group 4) → vault.jelly', () {
      expect(getShardInfo(_noon(2026, 4, 5)).mapKey, 'vault.jelly');
    });
  });

  // ─── Occurrence timing ───────────────────────────────────────────────────

  group('occurrence timing', () {
    // Start times since upstream #92/#95 (Dec 2026), LA wall-clock:
    //   Black group 0: 01:50, 09:50, 17:50          (4h each)
    //   Red   group 2: 01:40, 07:40, 13:40, 19:40   (3h each)
    //   Red   group 3: 02:20, 08:20, 14:20, 19:20
    //   Red   group 4: 03:30, 09:30, 15:30, 19:30
    // April is PDT, so LA midnight = 07:00 UTC.

    List<DateTime> starts(DateTime day) =>
        getShardInfo(day).occurrences.map((o) => o.start).toList();

    test('land is exactly 8m40s (520s) after start', () {
      for (final day in [_noon(2026, 4, 1), _noon(2026, 4, 8)]) {
        for (final occ in getShardInfo(day).occurrences) {
          expect(occ.land.difference(occ.start).inSeconds, 520);
        }
      }
    });

    test('Red shards last 3h (10800s)', () {
      for (final occ in getShardInfo(_noon(2026, 4, 1)).occurrences) {
        expect(occ.end.difference(occ.start).inSeconds, 10800);
      }
    });

    test('Black shards last 4h (14400s)', () {
      for (final occ in getShardInfo(_noon(2026, 4, 8)).occurrences) {
        expect(occ.end.difference(occ.start).inSeconds, 14400);
      }
    });

    test('Red days have 4 occurrences, Black days have 3', () {
      expect(getShardInfo(_noon(2026, 4, 1)).occurrences.length, 4);
      expect(getShardInfo(_noon(2026, 4, 3)).occurrences.length, 4);
      expect(getShardInfo(_noon(2026, 4, 5)).occurrences.length, 4);
      expect(getShardInfo(_noon(2026, 4, 2)).occurrences.length, 3);
      expect(getShardInfo(_noon(2026, 4, 8)).occurrences.length, 3);
    });

    test('Apr 8 (Black, group 0) starts 08:50, 16:50, 00:50+1 UTC', () {
      expect(starts(_noon(2026, 4, 8)), [
        DateTime.utc(2026, 4, 8, 8, 50),
        DateTime.utc(2026, 4, 8, 16, 50),
        DateTime.utc(2026, 4, 9, 0, 50),
      ]);
    });

    test('Apr 1 (Red, group 2) starts 08:40, 14:40, 20:40, 02:40+1 UTC', () {
      expect(starts(_noon(2026, 4, 1)), [
        DateTime.utc(2026, 4, 1, 8, 40),
        DateTime.utc(2026, 4, 1, 14, 40),
        DateTime.utc(2026, 4, 1, 20, 40),
        DateTime.utc(2026, 4, 2, 2, 40),
      ]);
    });

    test('Apr 3 (Red, group 3) starts 09:20, 15:20, 21:20, 02:20+1 UTC', () {
      expect(starts(_noon(2026, 4, 3)), [
        DateTime.utc(2026, 4, 3, 9, 20),
        DateTime.utc(2026, 4, 3, 15, 20),
        DateTime.utc(2026, 4, 3, 21, 20),
        DateTime.utc(2026, 4, 4, 2, 20),
      ]);
    });

    test('Apr 5 (Red, group 4) starts 10:30, 16:30, 22:30, 02:30+1 UTC', () {
      expect(starts(_noon(2026, 4, 5)), [
        DateTime.utc(2026, 4, 5, 10, 30),
        DateTime.utc(2026, 4, 5, 16, 30),
        DateTime.utc(2026, 4, 5, 22, 30),
        DateTime.utc(2026, 4, 6, 2, 30),
      ]);
    });

    test('Nov 1 2026 (clocks go back, Red group 2) keeps PST wall-clock times', () {
      // LA midnight is 07:00 UTC (PDT) but the day ends in PST (UTC-8), so
      // upstream shifts every start by +1h: 01:40, 07:40, 13:40, 19:40 PST.
      final info = getShardInfo(DateTime.utc(2026, 11, 1, 20));
      expect(info.hasShard, isTrue);
      expect(info.occurrences.map((o) => o.start).toList(), [
        DateTime.utc(2026, 11, 1, 9, 40),
        DateTime.utc(2026, 11, 1, 15, 40),
        DateTime.utc(2026, 11, 1, 21, 40),
        DateTime.utc(2026, 11, 2, 3, 40),
      ]);
    });

    test('Mar 11 2029 (clocks go forward, Red group 4) keeps PDT wall-clock times', () {
      // LA midnight is 08:00 UTC (PST) but the day ends in PDT (UTC-7), so
      // upstream shifts every start by -1h: 03:30, 09:30, 15:30, 19:30 PDT.
      final info = getShardInfo(DateTime.utc(2029, 3, 11, 20));
      expect(info.hasShard, isTrue);
      expect(info.occurrences.map((o) => o.start).toList(), [
        DateTime.utc(2029, 3, 11, 10, 30),
        DateTime.utc(2029, 3, 11, 16, 30),
        DateTime.utc(2029, 3, 11, 22, 30),
        DateTime.utc(2029, 3, 12, 2, 30),
      ]);
    });
  });

  // ─── ShardInfo helpers ───────────────────────────────────────────────────

  group('ShardInfo helpers', () {
    test('locationShort formats correctly', () {
      expect(getShardInfo(_noon(2026, 4, 1)).locationShort, 'Cave, Prairie');
      expect(getShardInfo(_noon(2026, 4, 8)).locationShort, 'Ice Rink, Valley');
    });

    test('activeOccurrence returns null on no-shard day', () {
      final info = getShardInfo(_noon(2026, 4, 7)); // no shard
      expect(info.activeOccurrence(_noon(2026, 4, 7)), isNull);
    });

    test('activeOccurrence returns occurrence during active window', () {
      // Apr 8 first occ: start=08:50, end=12:50 UTC
      final info = getShardInfo(_noon(2026, 4, 8));
      final now  = DateTime.utc(2026, 4, 8, 10, 0);
      final active = info.activeOccurrence(now);
      expect(active, isNotNull);
      expect(active!.start, DateTime.utc(2026, 4, 8, 8, 50));
    });

    test('activeOccurrence returns null before first occurrence starts', () {
      // Apr 8 first occ starts 08:50 UTC
      final info = getShardInfo(_noon(2026, 4, 8));
      final before = DateTime.utc(2026, 4, 8, 8, 0);
      expect(info.activeOccurrence(before), isNull);
    });

    test('nextOccurrence returns null on no-shard day', () {
      final info = getShardInfo(_noon(2026, 4, 7));
      expect(info.nextOccurrence(_noon(2026, 4, 7)), isNull);
    });

    test('nextOccurrence returns first upcoming', () {
      // Apr 8 first occ starts 08:50 UTC; query at 07:00 → returns first
      final info = getShardInfo(_noon(2026, 4, 8));
      final next = info.nextOccurrence(DateTime.utc(2026, 4, 8, 7, 0));
      expect(next, isNotNull);
      expect(next!.start, DateTime.utc(2026, 4, 8, 8, 50));
    });
  });

  // ─── getUpcomingOccurrences ──────────────────────────────────────────────

  group('getUpcomingOccurrences', () {
    // Use a time well before any Apr 8 occurrence (Apr 8 first occ = 08:50 UTC)
    final before = DateTime.utc(2026, 4, 8, 0, 0);

    test('returns requested count', () {
      expect(getUpcomingOccurrences(before, count: 5).length, 5);
    });

    test('all returned occurrences end after now', () {
      final occs = getUpcomingOccurrences(before, count: 5);
      for (final e in occs) {
        expect(e.occurrence.end.isAfter(before), isTrue,
            reason: 'occurrence ending ${e.occurrence.end} should be after $before');
      }
    });

    test('excludes occurrences that have already ended', () {
      // After all 3 Apr 8 occurrences have ended (last ends 00:50 Apr 9)
      final after = DateTime.utc(2026, 4, 9, 1, 0);
      final occs = getUpcomingOccurrences(after, count: 1);
      expect(occs.isNotEmpty, isTrue);
      expect(occs.first.occurrence.end.isAfter(after), isTrue);
    });

    test('skips an entire day listed in skippedShardDates', () {
      final apr8 = getShardInfo(before);
      final skipped = {apr8.date.toIso8601String()};
      final occs = getUpcomingOccurrences(before, count: 1, skippedShardDates: skipped);
      expect(occs.isNotEmpty, isTrue);
      expect(occs.first.info.date, isNot(apr8.date),
          reason: 'Apr 8 was skipped; first result must come from a later day');
    });

    test('skipping a day with all occurrences remaining still returns the next day', () {
      // Even when every occurrence is outstanding for the skipped day,
      // we should jump to the next shard day — not return empty.
      final apr8 = getShardInfo(before);
      final skipped = {apr8.date.toIso8601String()};
      final occs = getUpcomingOccurrences(before, count: 3, skippedShardDates: skipped);
      for (final e in occs) {
        expect(e.info.date, isNot(apr8.date));
      }
    });

    test('empty skippedShardDates behaves identically to no argument', () {
      final a = getUpcomingOccurrences(before, count: 3);
      final b = getUpcomingOccurrences(before, count: 3, skippedShardDates: const {});
      expect(a.map((e) => e.occurrence.start), b.map((e) => e.occurrence.start));
    });
  });

  // ─── findNextShard ───────────────────────────────────────────────────────

  group('findNextShard', () {
    test('finds next shard day when today has no shard', () {
      // Apr 7 has no shard; next should be Apr 8
      final next = findNextShard(_noon(2026, 4, 7));
      expect(next.date, getShardInfo(_noon(2026, 4, 8)).date);
    });

    test('returns current day if it has a shard and occurrences remain', () {
      // _noon = 12:00 UTC = 05:00 LA (PDT) — safely within Apr 8 LA, before last occ ends
      final result = findNextShard(_noon(2026, 4, 8));
      expect(result.date, getShardInfo(_noon(2026, 4, 8)).date);
    });

    test('onlyRed skips Black days', () {
      final result = findNextShard(_noon(2026, 4, 8), onlyRed: true);
      expect(result.isRed, isTrue);
    });

    test('onlyRed=false skips Red days', () {
      final result = findNextShard(_noon(2026, 4, 1), onlyRed: false);
      expect(result.isRed, isFalse);
    });
  });
}
