// Dart port of shard.ts from https://github.com/PlutoyDev/sky-shards
// Logic: America/Los_Angeles day determines colour, realm, group, and occurrence times.
// No remote-config overrides are applied here — pure schedule only.

import 'package:timezone/timezone.dart' as tz;

// ---------- Constants (from shard.ts) ----------

const int _landOffsetSec = 8 * 60 + 40; // 8m 40s after start
const int _endOffsetSec = 4 * 3600; // 4h after start
const int _blackIntervalSec = 8 * 3600; // 8h between occurrences
const int _redIntervalSec = 6 * 3600; // 6h between occurrences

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
  final int intervalSec;
  final int offsetSec;
  final List<String> maps; // one per realm (prairie…vault)
  final double? defRewardAC;

  const _ShardGroup({
    required this.noShardWkDay,
    required this.intervalSec,
    required this.offsetSec,
    required this.maps,
    this.defRewardAC,
  });
}

const _groups = <_ShardGroup>[
  // index 0 — black
  _ShardGroup(
    noShardWkDay: [6, 7],
    intervalSec: _blackIntervalSec,
    offsetSec: 1 * 3600 + 50 * 60,
    maps: ['prairie.butterfly', 'forest.brook', 'valley.rink', 'wasteland.temple', 'vault.starlight'],
  ),
  // index 1 — black
  _ShardGroup(
    noShardWkDay: [7, 1],
    intervalSec: _blackIntervalSec,
    offsetSec: 2 * 3600 + 10 * 60,
    maps: ['prairie.village', 'forest.boneyard', 'valley.rink', 'wasteland.battlefield', 'vault.starlight'],
  ),
  // index 2 — red
  _ShardGroup(
    noShardWkDay: [1, 2],
    intervalSec: _redIntervalSec,
    offsetSec: 7 * 3600 + 40 * 60,
    maps: ['prairie.cave', 'forest.end', 'valley.dreams', 'wasteland.graveyard', 'vault.jelly'],
    defRewardAC: 2,
  ),
  // index 3 — red
  _ShardGroup(
    noShardWkDay: [2, 3],
    intervalSec: _redIntervalSec,
    offsetSec: 2 * 3600 + 20 * 60,
    maps: ['prairie.bird', 'forest.tree', 'valley.dreams', 'wasteland.crab', 'vault.jelly'],
    defRewardAC: 2.5,
  ),
  // index 4 — red
  _ShardGroup(
    noShardWkDay: [3, 4],
    intervalSec: _redIntervalSec,
    offsetSec: 3 * 3600 + 30 * 60,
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

  // firstStart = start of LA day + group offset (as UTC)
  var firstStart = todayLA.add(Duration(seconds: group.offsetSec));

  // DST boundary correction (mirrors the Luxon DST check on Sundays)
  if (dayOfWk == DateTime.sunday &&
      todayLA.timeZoneOffset != firstStart.timeZoneOffset) {
    final firstStartIsDST = firstStart.timeZoneOffset > const Duration(hours: -8);
    firstStart = firstStart.add(Duration(hours: firstStartIsDST ? -1 : 1));
  }

  final occurrences = List.generate(3, (i) {
    final start = firstStart.add(Duration(seconds: group.intervalSec * i)).toUtc();
    final land = start.add(const Duration(seconds: _landOffsetSec));
    final end = start.add(const Duration(seconds: _endOffsetSec));
    return ShardOccurrence(start: start, land: land, end: end);
  });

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
