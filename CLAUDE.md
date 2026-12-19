# Sky Shard Countdown — Claude Code Guide

This file tells Claude Code how this app works, what has been built, and how to maintain it.

## App overview

- **Platform**: Flutter (Android)
- **Language**: Dart (Kotlin for Android receiver)
- **Key source**: `lib/shard_calculator.dart` — full port of the sky-shards TypeScript schedule logic
- **Original repo**: https://github.com/PlutoyDev/sky-shards (schedule logic in `src/data/shard.ts`, human-readable rules in `ShardPredictionRule.md`)
- **Last synced with upstream**: commit `77c0f83` (14 Dec 2026), which includes the Red shard schedule change from upstream issues #92 and #95. To check for newer changes, compare upstream commits since then.

## How the schedule is calculated

All logic lives in `lib/shard_calculator.dart`. Key constants:

| Symbol | Value | Meaning |
|---|---|---|
| `_landOffsetSec` | 520 s (8m40s) | Seconds after `start` when shard becomes visible |
| `_blackEndOffsetSec` | 14400 s (4h) | Seconds after `start` when a Black shard despawns |
| `_redEndOffsetSec` | 10800 s (3h) | Seconds after `start` when a Red shard despawns |
| `_groups` | list of 5 | One entry per shard group; determines start times, duration, maps, no-shard days |

The day's shard is determined by `America/Los_Angeles` midnight:
- **Colour**: odd day-of-month → Red, even → Black
- **Realm** (`realmIdx`): `(dayOfMth - 1) % 5` → cycles prairie → forest → valley → wasteland → vault
- **Group** (`infoIndex`): Red days cycle through groups 2/3/4; Black days cycle through 0/1

Each group lists its own start times (`startOffsetsSec`, seconds after LA midnight), because the gaps are not even:

| Group | Days of month | Start times (LA) |
|---|---|---|
| 0 Black | 4/8/12/… | 01:50, 09:50, 17:50 |
| 1 Black | 2/6/10/… | 02:10, 10:10, 18:10 |
| 2 Red | 1/7/13/19/25/31 | 01:40, 07:40, 13:40, 19:40 |
| 3 Red | 3/9/15/21/27 | 02:20, 08:20, 14:20, 19:20 |
| 4 Red | 5/11/17/23/29 | 03:30, 09:30, 15:30, 19:30 |

On a Sunday when the clocks change, every start is shifted by an hour so it keeps its wall-clock time (mirrors upstream).

## What is NOT included

Remote overrides from the live spreadsheet (upstream `src/data/remoteConfig.ts`) are intentionally excluded. The app shows only the standard repeating schedule.

---

## Key files

| File | Purpose |
|---|---|
| `lib/shard_calculator.dart` | All schedule logic — `getShardInfo`, `getUpcomingOccurrences`, `findNextShard` |
| `lib/home_screen.dart` | Main UI — hero card, occurrence list, skip/undo |
| `lib/notification_service.dart` | Scheduling, persistent notification, skip persistence helpers |
| `lib/settings_screen.dart` | Settings UI — cape picker, notification toggles, reschedule button |
| `lib/main.dart` | App entry point, Workmanager callback dispatcher |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Icon switching via `PackageManager` |
| `android/app/src/main/kotlin/.../BootReceiver.kt` | Enqueues Workmanager task on device boot |

---

## Features

### Shard schedule
- Shows next shard with colour, realm, location, countdown to land, and phase (upcoming / erupting / active)
- Lists upcoming occurrences with day-group headers
- All times calculated from the standard repeating schedule; no remote overrides

### Skip / tick
- Users can skip/undo individual shard days from the UI
- Skip state is persisted to `SharedPreferences` (`skipped_shard_dates` key) and restored on relaunch
- Past skip keys are automatically pruned on load so stale entries never accumulate
- Skips propagate to both scheduled reminders and the persistent notification immediately

### Notifications
- **Scheduled reminders**: two per shard occurrence — 1 hour and 5 minutes before `land` (6 a day on Black days, 8 on Red days)
- **Persistent notification**: always-visible, refreshes on app open, boot, and each skip toggle; shows the next non-skipped shard
- Both notification types respect the skip set
- Small status-bar icon: `ic_launcher_white_fg` (white cape silhouette on transparent — Android tints it)
- Large icon in expanded view: red cape (c4) for Red shards, white cape (c11) for Black shards

### Launcher icons
- 12 pre-made coloured cape PNGs (`assets/cape_icons/c0_tan.png` … `c11_white.png`)
- User picks a cape colour in Settings; the launcher icon switches instantly via `PackageManager` activity-alias switching
- Adaptive icons (API 26+): `mipmap-anydpi-v26/ic_launcher_cN.xml` — background from `@color/ic_launcher_background` (#0D0D1A), foreground from `@drawable/ic_launcher_NAME_fg` (RGBA PNG, cape scaled to 75% of canvas for safe-zone compliance)
- Legacy launcher icons (API < 26): `mipmap-{density}/ic_launcher_cN.png` (with dark background baked in)
- `AndroidManifest.xml` declares 12 activity aliases (`CapeAlias_0`–`CapeAlias_11`); default is `CapeAlias_11` (white)

### Boot-on-start
- `BootReceiver.kt` listens for `BOOT_COMPLETED` and enqueues a Workmanager task
- `callbackDispatcher` in `lib/main.dart` handles the task: re-initialises notifications, reschedules reminders (with persisted skips), refreshes the persistent notification
- Toggle in Settings controls whether the receiver is active

---

## How to update the schedule logic

### Scenario A: Minor constant change (e.g. land offset changed)
1. Check upstream `src/data/shard.ts` on GitHub
2. Find the changed constant in `lib/shard_calculator.dart` and update it
3. Run `flutter test` to verify tests pass, then `flutter build apk --release`

### Scenario B: A group's start times, duration, or no-shard days changed
Edit the relevant entry in `_groups` in `lib/shard_calculator.dart`:
- Indices 0, 1 → Black shards
- Indices 2, 3, 4 → Red shards

### Scenario C: Map locations changed
Update the `maps` list inside the affected `_ShardGroup`, and update `mapShortName` / `realmShortName` / `realmFullName` at the top of `lib/shard_calculator.dart`.

### Scenario D: Day-selection formula changed
The formula for `infoIndex` and `realmIdx` is near the top of `getShardInfo()`. Compare with upstream TypeScript in `src/data/shard.ts`:
```typescript
const realmIdx = override?.realm ?? (dayOfMth - 1) % 5;
const infoIndex = override?.group ?? (dayOfMth % 2 === 1 ? (((dayOfMth - 1) / 2) % 3) + 2 : (dayOfMth / 2) % 2);
```

### Scenario E: Completely new structure
1. Read the new `src/data/shard.ts` from upstream
2. Re-port `getShardInfo` and `findNextShard` into `lib/shard_calculator.dart`, keeping the same return types (`ShardInfo`, `ShardOccurrence`)
3. The UI in `lib/home_screen.dart` and `lib/settings_screen.dart` does not need to change unless field names changed

---

## Build commands

```bash
# Run unit tests
flutter test

# Analyse for errors
flutter analyze

# Run on a connected Android device or emulator
flutter run

# Build a release APK (build number from timestamp)
flutter build apk --release --build-number="$(date +%Y%m%d%H)"

# Output APK location
# build/app/outputs/flutter-apk/app-release.apk
```

## Icon regeneration (if source PNGs change)

Source PNGs live in `assets/cape_icons/` (1024×1024, `#0D0D1A` background).

```bash
# Adaptive foreground drawables (transparent background, 75% safe-zone scaling)
for entry in "mdpi:108" "hdpi:162" "xhdpi:216" "xxhdpi:324" "xxxhdpi:432"; do
  density="${entry%%:*}"; full="${entry##*:}"; cape=$(( full * 3 / 4 ))
  for src in assets/cape_icons/*.png; do
    color=$(basename "$src" .png | sed 's/^c[0-9]*_//')
    magick "$src" -fuzz 5% -transparent "#0D0D1A" \
      -resize "${cape}x${cape}" -background none -gravity center \
      -extent "${full}x${full}" -define png:color-type=6 -depth 8 \
      "android/app/src/main/res/drawable-${density}/ic_launcher_${color}_fg.png"
  done
done

# Legacy mipmap PNGs (dark background, standard launcher sizes)
for entry in "mdpi:48" "hdpi:72" "xhdpi:96" "xxhdpi:144" "xxxhdpi:192"; do
  density="${entry%%:*}"; sz="${entry##*:}"
  for src in assets/cape_icons/*.png; do
    idx=$(basename "$src" .png | grep -o '^c[0-9]*' | tr -d 'c')
    magick "$src" -resize "${sz}x${sz}" \
      "android/app/src/main/res/mipmap-${density}/ic_launcher_c${idx}.png"
  done
done
```

## Tests

```bash
flutter test                          # all tests
flutter test test/shard_calculator_test.dart   # schedule logic only
flutter test test/skip_persistence_test.dart   # skip persistence only
```

| Test file | What it covers |
|---|---|
| `test/shard_calculator_test.dart` | Colour alternation, realm cycling, `hasShard`, map keys, occurrence timing (absolute UTC values), `getUpcomingOccurrences` with and without skip filter, `findNextShard` |
| `test/skip_persistence_test.dart` | `saveSkippedShardDates` / `loadSkippedShardDates` round-trips, past-key pruning, write-back verification |

**Note on integration / widget tests**: The UI and notification plugin require a real device or emulator. Run `flutter run` and exercise the skip flow manually to verify end-to-end behaviour. The unit tests above cover all pure-Dart logic.
