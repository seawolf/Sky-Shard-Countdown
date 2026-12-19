// Dart port of src/data/shard.ts from https://github.com/PlutoyDev/sky-shards
// (synced with upstream 77c0f83, 14 Dec 2026 — Red shard schedule change #92/#95)
// Logic: America/Los_Angeles day determines colour, realm, group, and occurrence times.
// No remote-config overrides are applied here — pure schedule only.

import 'package:timezone/timezone.dart' as tz;

// ---------- Constants (from src/data/shard.ts) ----------

const int _landOffsetSec = 8 * 60 + 40; // 8m 40s after start
// Upstream #92 (Dec 2026): Red shards were shortened to 3h; Black stays 4h.
const int _blackEndOffsetSec = 4 * 3600; // 4h after start
const int _redEndOffsetSec = 3 * 3600; // 3h after start

// Shorthands for writing start times as seconds after LA midnight.
const int _h = 3600;
const int _m = 60;

// ---------- Map display names ----------

const mapShortName = <String, String>{
  'prairie.butterfly': 'Butterfly Field',
  'prairie.village': 'Village Islands',
  'prairie.cave': 'Cave',
  'prairie.bird': 'Bird Nest',
  'prairie.island': 'Sanctuary Island',
  'forest.brook': 'Forest Brook',
  'forest.boneyard': 'Boneyard',
  'forest.end': 'Forest Garden',
  'forest.tree': 'Treehouse',
  'forest.sunny': 'Elevated Clearing',
  'valley.rink': 'Ice Rink',
  'valley.dreams': 'Village of Dreams',
  'valley.hermit': 'Hermit Valley',
  'wasteland.temple': 'Broken Temple',
  'wasteland.battlefield': 'Battlefield',
  'wasteland.graveyard': 'Graveyard',
  'wasteland.crab': 'Crabfield',
  'wasteland.ark': 'Forgotten Ark',
  'vault.starlight': 'Starlight Desert',
  'vault.jelly': 'Jellyfish Cove',
};

const realmShortName = <String, String>{
  'prairie': 'Prairie',
  'forest': 'Forest',
  'valley': 'Valley',
  'wasteland': 'Wasteland',
  'vault': 'Vault',
};

const realmFullName = <String, String>{
  'prairie': 'Daylight Prairie',
  'forest': 'Hidden Forest',
  'valley': 'Valley of Triumph',
  'wasteland': 'Golden Wasteland',
  'vault': 'Vault of Knowledge',
};

// ---------- Schedule table (mirrors shardsInfo in shard.ts) ----------

class _ShardGroup {
  final List<int> noShardWkDay; // ISO weekday: 1=Mon … 7=Sun
  /// Start of each occurrence, in seconds after LA midnight. Since upstream
  /// #92 these are listed explicitly: Red days have 4 and the gaps are uneven.
  final List<int> startOffsetsSec;
  final int endOffsetSec;
  final List<String> maps; // one per realm (prairie…vault)
  final double? defRewardAC;

  const _ShardGroup({
    required this.noShardWkDay,
    required this.startOffsetsSec,
    required this.endOffsetSec,
    required this.maps,
    this.defRewardAC,
  });
}

const _groups = <_ShardGroup>[
  // index 0 — black, days 4/8/12/16/20/24/28
  _ShardGroup(
    noShardWkDay: [6, 7],
    startOffsetsSec: [1 * _h + 50 * _m, 9 * _h + 50 * _m, 17 * _h + 50 * _m],
    endOffsetSec: _blackEndOffsetSec,
    maps: ['prairie.butterfly', 'forest.brook', 'valley.rink', 'wasteland.temple', 'vault.starlight'],
  ),
  // index 1 — black, days 2/6/10/14/18/22/26/30
  _ShardGroup(
    noShardWkDay: [7, 1],
    startOffsetsSec: [2 * _h + 10 * _m, 10 * _h + 10 * _m, 18 * _h + 10 * _m],
    endOffsetSec: _blackEndOffsetSec,
    maps: ['prairie.village', 'forest.boneyard', 'valley.rink', 'wasteland.battlefield', 'vault.starlight'],
  ),
  // index 2 — red, days 1/7/13/19/25/31
  _ShardGroup(
    noShardWkDay: [1, 2],
    startOffsetsSec: [1 * _h + 40 * _m, 7 * _h + 40 * _m, 13 * _h + 40 * _m, 19 * _h + 40 * _m],
    endOffsetSec: _redEndOffsetSec,
    maps: ['prairie.cave', 'forest.end', 'valley.dreams', 'wasteland.graveyard', 'vault.jelly'],
    defRewardAC: 2,
  ),
  // index 3 — red, days 3/9/15/21/27
  _ShardGroup(
    noShardWkDay: [2, 3],
    startOffsetsSec: [2 * _h + 20 * _m, 8 * _h + 20 * _m, 14 * _h + 20 * _m, 19 * _h + 20 * _m],
    endOffsetSec: _redEndOffsetSec,
    maps: ['prairie.bird', 'forest.tree', 'valley.dreams', 'wasteland.crab', 'vault.jelly'],
    defRewardAC: 2.5,
  ),
  // index 4 — red, days 5/11/17/23/29
  _ShardGroup(
    noShardWkDay: [3, 4],
    startOffsetsSec: [3 * _h + 30 * _m, 9 * _h + 30 * _m, 15 * _h + 30 * _m, 19 * _h + 30 * _m],
    endOffsetSec: _redEndOffsetSec,
    maps: ['prairie.island', 'forest.sunny', 'valley.hermit', 'wasteland.ark', 'vault.jelly'],
    defRewardAC: 3.5,
  ),
];

const _overrideRewardAC = <String, double>{
  'forest.end': 2.5,
  'valley.dreams': 2.5,
  'forest.tree': 3.5,
  'vault.jelly': 3.5,
};

const _realms = ['prairie', 'forest', 'valley', 'wasteland', 'vault'];

// ---------- Data classes ----------

class ShardOccurrence {
  final DateTime start; // UTC
  final DateTime land; // UTC — when shard becomes visible
  final DateTime end; // UTC

  const ShardOccurrence({required this.start, required this.land, required this.end});
}

class ShardInfo {
  final DateTime date; // the local date this info is for (UTC)
  final bool isRed;
  final bool hasShard;
  final String mapKey; // e.g. 'prairie.cave'
  final String realm; // e.g. 'prairie'
  final List<ShardOccurrence> occurrences;
  final double? rewardAC;

  const ShardInfo({
    required this.date,
    required this.isRed,
    required this.hasShard,
    required this.mapKey,
    required this.realm,
    required this.occurrences,
    this.rewardAC,
  });

  String get locationShort {
    final place = mapShortName[mapKey] ?? mapKey;
    final area = realmShortName[realm] ?? realm;
    return '$place, $area';
  }

  String get locationFull {
    final place = mapShortName[mapKey] ?? mapKey;
    final area = realmFullName[realm] ?? realm;
    return '$place, $area';
  }

  /// Returns the occurrence that is currently active (started, not yet ended),
  /// or null if none is active right now.
  ShardOccurrence? activeOccurrence(DateTime now) {
    if (!hasShard) return null;
    for (final o in occurrences) {
      if (now.isAfter(o.start) && now.isBefore(o.end)) return o;
    }
    return null;
  }

  /// Returns the next occurrence that hasn't started yet.
  ShardOccurrence? nextOccurrence(DateTime now) {
    if (!hasShard) return null;
    for (final o in occurrences) {
      if (now.isBefore(o.start)) return o;
    }
    return null;
  }
}

// ---------- Core calculation (mirrors getShardInfo in shard.ts) ----------

ShardInfo getShardInfo(DateTime utcDate) {
  final la = tz.getLocation('America/Los_Angeles');

  // Convert to LA "today" (start of day in LA time)
  final inLA = tz.TZDateTime.from(utcDate, la);
  final todayLA = tz.TZDateTime(la, inLA.year, inLA.month, inLA.day);

  final dayOfMth = todayLA.day;
  final dayOfWk = todayLA.weekday; // 1=Mon … 7=Sun

  final isRed = dayOfMth % 2 == 1;
  final realmIdx = (dayOfMth - 1) % 5;

  // Mirror: isRed ? (((dayOfMth-1)/2)%3)+2 : (dayOfMth/2)%2
  final infoIndex = isRed ? ((dayOfMth - 1) ~/ 2 % 3) + 2 : (dayOfMth ~/ 2) % 2;

  final group = _groups[infoIndex];
  final hasShard = !group.noShardWkDay.contains(dayOfWk);
  final mapKey = group.maps[realmIdx];
  final realm = _realms[realmIdx];

  final rewardAC = isRed ? (_overrideRewardAC[mapKey] ?? group.defRewardAC) : null;

  // Offsets are added as elapsed time from LA midnight (like Luxon's plus()).
  var startFrom = todayLA;

  // DST correction (mirrors upstream): if the clocks change during this
  // Sunday, shift every occurrence by an hour so it keeps its wall-clock time.
  final endOfDayLA = tz.TZDateTime(la, todayLA.year, todayLA.month, todayLA.day, 23, 59, 59, 999);
  if (dayOfWk == DateTime.sunday &&
      todayLA.timeZoneOffset != endOfDayLA.timeZoneOffset) {
    final endIsDST = endOfDayLA.timeZoneOffset > const Duration(hours: -8);
    startFrom = startFrom.add(Duration(hours: endIsDST ? -1 : 1));
  }

  final occurrences = group.startOffsetsSec.map((offsetSec) {
    final start = startFrom.add(Duration(seconds: offsetSec)).toUtc();
    return ShardOccurrence(
      start: start,
      land: start.add(const Duration(seconds: _landOffsetSec)),
      end: start.add(Duration(seconds: group.endOffsetSec)),
    );
  }).toList();

  return ShardInfo(
    date: todayLA.toUtc(),
    isRed: isRed,
    hasShard: hasShard,
    mapKey: mapKey,
    realm: realm,
    occurrences: occurrences,
    rewardAC: rewardAC,
  );
}

// ---------- findNextShard (mirrors findNextShard in shard.ts) ----------

/// Finds the ShardInfo for the day on/after [from] that has a shard.
/// Pass [onlyRed] / [onlyBlack] to filter.
ShardInfo findNextShard(DateTime from, {bool? onlyRed}) {
  final info = getShardInfo(from);
  if (info.hasShard &&
      from.isBefore(info.occurrences.last.end) &&
      (onlyRed == null || onlyRed == info.isRed)) {
    return info;
  }
  return findNextShard(from.add(const Duration(days: 1)), onlyRed: onlyRed);
}

// ---------- Helpers for UI ----------

/// Returns the next [count] shard occurrences that haven't ended yet, starting
/// from [now]. Searches up to 14 days ahead — more than enough for any [count].
/// Includes occurrences that are currently erupting or active.
/// Pass [skippedShardDates] (ISO-string keys from [ShardInfo.date]) to exclude
/// entire days that the user has ticked/skipped.
List<({ShardInfo info, ShardOccurrence occurrence})> getUpcomingOccurrences(
  DateTime now, {
  int count = 5,
  Set<String> skippedShardDates = const {},
}) {
  final results = <({ShardInfo info, ShardOccurrence occurrence})>[];
  for (int d = 0; d <= 14 && results.length < count; d++) {
    final info = getShardInfo(now.add(Duration(days: d)));
    if (!info.hasShard) continue;
    if (skippedShardDates.contains(info.date.toIso8601String())) continue;
    for (final occ in info.occurrences) {
      if (occ.end.isAfter(now)) {
        results.add((info: info, occurrence: occ));
        if (results.length >= count) break;
      }
    }
  }
  return results;
}
