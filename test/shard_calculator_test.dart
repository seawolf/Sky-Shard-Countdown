// Tests for lib/shard_calculator.dart
//
// Reference dates (all times UTC, PDT = UTC-7 in April):
//   Apr 1 2026 (Wed) — Red,   prairie,   group 2, hasShard=true
//   Apr 2 2026 (Thu) — Black, forest,    group 1, hasShard=true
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
    test('land is exactly 8m40s (520s) after start', () {
      final occ = getShardInfo(_noon(2026, 4, 1)).occurrences.first;
      expect(occ.land.difference(occ.start).inSeconds, 520);
    });

    test('end is exactly 4h (14400s) after start', () {
      final occ = getShardInfo(_noon(2026, 4, 1)).occurrences.first;
      expect(occ.end.difference(occ.start).inSeconds, 14400);
    });

    test('Red shard occurrences are 6h apart', () {
      final occs = getShardInfo(_noon(2026, 4, 1)).occurrences;
      expect(occs[1].start.difference(occs[0].start).inHours, 6);
      expect(occs[2].start.difference(occs[1].start).inHours, 6);
    });

    test('Black shard occurrences are 8h apart', () {
      final occs = getShardInfo(_noon(2026, 4, 8)).occurrences;
      expect(occs[1].start.difference(occs[0].start).inHours, 8);
      expect(occs[2].start.difference(occs[1].start).inHours, 8);
    });

    test('Apr 8 first occurrence starts at 08:50 UTC (group 0 offset=1h50m, PDT midnight=07:00 UTC)', () {
      final start = getShardInfo(_noon(2026, 4, 8)).occurrences.first.start;
      expect(start, DateTime.utc(2026, 4, 8, 8, 50, 0));
    });

    test('Apr 1 first occurrence starts at 14:40 UTC (group 2 offset=7h40m, PDT midnight=07:00 UTC)', () {
      final start = getShardInfo(_noon(2026, 4, 1)).occurrences.first.start;
      expect(start, DateTime.utc(2026, 4, 1, 14, 40, 0));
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

    test('skipping a day with 3 remaining occurrences still returns the next day', () {
      // Even when 3 occurrences are outstanding for the skipped day,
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
