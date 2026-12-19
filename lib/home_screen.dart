import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'notification_service.dart';
import 'shard_calculator.dart';
import 'settings_screen.dart' show getPersistentNotif;

// ─────────────────────────────────────────────────────────────
// Realm theming
// ─────────────────────────────────────────────────────────────

const _realmBg = <String, Color>{
  'prairie':   Color(0xFF1E1608),
  'forest':    Color(0xFF081810),
  'valley':    Color(0xFF081020),
  'wasteland': Color(0xFF1C1005),
  'vault':     Color(0xFF100820),
};

const _realmAccent = <String, Color>{
  'prairie':   Color(0xFFC8940A),
  'forest':    Color(0xFF2E8B57),
  'valley':    Color(0xFF4A7FC0),
  'wasteland': Color(0xFFCC6010),
  'vault':     Color(0xFF8060D0),
};

Color _bg(String realm)     => _realmBg[realm]     ?? const Color(0xFF1A1A2E);
Color _accent(String realm) => _realmAccent[realm] ?? Colors.white54;

// ─────────────────────────────────────────────────────────────
// Occurrence phase
// ─────────────────────────────────────────────────────────────

enum _Phase { upcoming, erupting, active, ended }

_Phase _phaseOf(ShardOccurrence occ, DateTime now) {
  if (now.isAfter(occ.end))    return _Phase.ended;
  if (now.isBefore(occ.start)) return _Phase.upcoming;
  if (now.isBefore(occ.land))  return _Phase.erupting;
  return _Phase.active;
}

// ─────────────────────────────────────────────────────────────
// Shard list helper — one ShardInfo per day
// ─────────────────────────────────────────────────────────────

List<ShardInfo> _getUpcomingShards(DateTime now, {int count = 6}) {
  final results = <ShardInfo>[];
  for (int d = 0; d <= 21 && results.length < count; d++) {
    final info = getShardInfo(now.add(Duration(days: d)));
    if (!info.hasShard) continue;
    if (info.occurrences.last.end.isAfter(now)) results.add(info);
  }
  return results;
}

// ─────────────────────────────────────────────────────────────
// HomeScreen
// ─────────────────────────────────────────────────────────────

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Timer _timer;
  DateTime _now = DateTime.now().toUtc();

  /// ISO-string keys (info.date) of shards the user has skipped this session.
  final Set<String> _skipped = {};

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1),
        (_) => setState(() => _now = DateTime.now().toUtc()));
    _loadSkips();
  }

  Future<void> _loadSkips() async {
    final saved = await loadSkippedShardDates();
    if (mounted && saved.isNotEmpty) setState(() => _skipped.addAll(saved));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _shardKey(ShardInfo info) => info.date.toIso8601String();
  bool   _isSkipped(ShardInfo info) => _skipped.contains(_shardKey(info));

  Future<void> _toggleSkip(ShardInfo info) async {
    setState(() {
      if (_isSkipped(info)) {
        _skipped.remove(_shardKey(info));
      } else {
        _skipped.add(_shardKey(info));
      }
    });
    final skipped = Set<String>.unmodifiable(_skipped);
    // Persist, reschedule reminders, and refresh persistent notification.
    saveSkippedShardDates(skipped);
    scheduleShardNotifications(skippedShardDates: skipped);
    if (await getPersistentNotif()) {
      updatePersistentNotification(skippedShardDates: skipped);
    }
  }

  ShardInfo? _primaryShard(List<ShardInfo> shards) {
    for (final s in shards) {
      if (!_isSkipped(s)) return s;
    }
    return null;
  }

  List<ShardInfo> _displayShards() =>
      _getUpcomingShards(_now, count: 6 + _skipped.length);

  @override
  Widget build(BuildContext context) {
    final shards  = _displayShards();
    final primary = _primaryShard(shards);

    // List shows everything except the primary shard (already in the hero card).
    final listShards = primary == null
        ? shards
        : shards.where((s) => s.date != primary.date).toList();

    final heroCard = primary == null
        ? const _NoUpcomingCard()
        : _PrimaryCard(
            info: primary,
            now: _now,
            onSkip: () => _toggleSkip(primary),
          );

    final upcomingList = _ShardList(
      shards: listShards,
      now: _now,
      isSkipped: _isSkipped,
      onToggleSkip: _toggleSkip,
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0D1A),
        title: const Text('Sky Shard Countdown',
            style: TextStyle(color: Colors.white70, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white54),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
        ],
      ),
      body: OrientationBuilder(builder: (context, orientation) {
        if (orientation == Orientation.landscape) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: MediaQuery.of(context).size.width * 0.44,
                child: SingleChildScrollView(child: heroCard),
              ),
              const VerticalDivider(width: 1, color: Colors.white12),
              Expanded(child: upcomingList),
            ],
          );
        }
        return Column(children: [
          heroCard,
          const Divider(height: 1, color: Colors.white12),
          Expanded(child: upcomingList),
        ]);
      }),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Primary hero card — shows all three occurrence windows
// ─────────────────────────────────────────────────────────────

class _PrimaryCard extends StatelessWidget {
  final ShardInfo info;
  final DateTime now;
  final VoidCallback onSkip;

  const _PrimaryCard({
    required this.info,
    required this.now,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final shardColor = info.isRed ? const Color(0xFFE53935) : const Color(0xFF757575);
    final accentColor = _accent(info.realm);

    // Focus occurrence: first erupting/active one, or first upcoming.
    ShardOccurrence focus = info.occurrences.last;
    _Phase focusPhase = _Phase.ended;
    for (final occ in info.occurrences) {
      final p = _phaseOf(occ, now);
      if (p == _Phase.erupting || p == _Phase.active) {
        focus = occ; focusPhase = p; break;
      }
      if (p == _Phase.upcoming && focusPhase != _Phase.erupting && focusPhase != _Phase.active) {
        focus = occ; focusPhase = p; break;
      }
    }

    final target = focusPhase == _Phase.active ? focus.end : focus.land;
    final remaining = target.difference(now);

    final statusLabel = switch (focusPhase) {
      _Phase.upcoming  => 'Next lands in',
      _Phase.erupting  => 'Erupting — lands in',
      _Phase.active    => 'Active — ends in',
      _Phase.ended     => 'Ended',
    };

    final anyLive = focusPhase == _Phase.erupting || focusPhase == _Phase.active;

    return Container(
      margin: const EdgeInsets.all(14),
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
      decoration: BoxDecoration(
        color: _bg(info.realm),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: shardColor.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Location + skip ──────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _ShardIcon(isActive: anyLive, color: shardColor, size: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mapShortName[info.mapKey] ?? info.mapKey,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold),
                    ),
                    Text(
                      realmFullName[info.realm] ?? info.realm,
                      style: TextStyle(color: accentColor, fontSize: 13),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onSkip,
                icon: const Icon(Icons.check_circle_outline, size: 15),
                label: const Text('Skip'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white38,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  textStyle: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Countdown ─────────────────────────────────
          Text(statusLabel,
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          if (focusPhase != _Phase.ended) ...[
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                _CountdownText(remaining: remaining, color: shardColor, large: true),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    _formatLocalDateTime(target),
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // ── Three occurrence rows ─────────────────────
          for (int i = 0; i < info.occurrences.length; i++)
            _OccurrenceRow(
              ordinal: i + 1,
              occ: info.occurrences[i],
              phase: _phaseOf(info.occurrences[i], now),
              shardColor: shardColor,
              now: now,
              showCountdown: true,
            ),
        ],
      ),
    );
  }
}

class _NoUpcomingCard extends StatelessWidget {
  const _NoUpcomingCard();
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: const Row(children: [
          Icon(Icons.circle_outlined, color: Color(0xFF424242), size: 34),
          SizedBox(width: 14),
          Text('No upcoming shards',
              style: TextStyle(color: Colors.white38, fontSize: 16)),
        ]),
      );
}

// ─────────────────────────────────────────────────────────────
// Single occurrence row (used in both primary card + list panels)
// ─────────────────────────────────────────────────────────────

class _OccurrenceRow extends StatelessWidget {
  final int ordinal;
  final ShardOccurrence occ;
  final _Phase phase;
  final Color shardColor;
  final DateTime now;
  final bool showCountdown; // true in primary card, false in list panels

  const _OccurrenceRow({
    required this.ordinal,
    required this.occ,
    required this.phase,
    required this.shardColor,
    required this.now,
    required this.showCountdown,
  });

  @override
  Widget build(BuildContext context) {
    final isEnded  = phase == _Phase.ended;
    final isLive   = phase == _Phase.erupting || phase == _Phase.active;

    final numColor  = isEnded ? Colors.white12 : (isLive ? shardColor : Colors.white38);
    final timeColor = isEnded ? Colors.white12 : (isLive ? Colors.white70 : Colors.white38);
    final iconAlpha = isEnded ? 0.15 : 1.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          // Ordinal
          SizedBox(
            width: 18,
            child: Text(
              '$ordinal',
              style: TextStyle(
                color: numColor,
                fontSize: 12,
                fontWeight: isLive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),

          const SizedBox(width: 4),

          // Timeline: ⚡ start → ● land → ■ end
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Icon(Icons.bolt, size: 11,
                      color: Colors.orange.shade700.withValues(alpha: iconAlpha)),
                  const SizedBox(width: 2),
                  Text(_formatLocalTime(occ.start),
                      style: TextStyle(color: timeColor, fontSize: 12)),
                  Text('  →  ',
                      style: TextStyle(color: Colors.white12, fontSize: 11)),
                  Icon(Icons.circle, size: 10,
                      color: shardColor.withValues(alpha: isEnded ? 0.15 : 1.0)),
                  const SizedBox(width: 2),
                  Text(_formatLocalTime(occ.land),
                      style: TextStyle(color: timeColor, fontSize: 12)),
                  Text('  →  ',
                      style: TextStyle(color: Colors.white12, fontSize: 11)),
                  Icon(Icons.stop_circle_outlined, size: 11,
                      color: Colors.white24.withValues(alpha: iconAlpha)),
                  const SizedBox(width: 2),
                  Text(_formatLocalTime(occ.end),
                      style: TextStyle(color: timeColor, fontSize: 12)),
                ],
              ),
            ),
          ),

          // Right: badge or countdown
          if (isLive)
            _PhaseBadge(phase: phase, shardColor: shardColor)
          else if (showCountdown && phase == _Phase.upcoming)
            _CountdownText(
              remaining: occ.land.difference(now),
              color: Colors.white24,
              large: false,
            ),
        ],
      ),
    );
  }
}

class _PhaseBadge extends StatelessWidget {
  final _Phase phase;
  final Color shardColor;
  const _PhaseBadge({required this.phase, required this.shardColor});

  @override
  Widget build(BuildContext context) {
    final label = phase == _Phase.erupting ? 'ERUPTING' : 'ACTIVE';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: shardColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: shardColor.withValues(alpha: 0.35), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: shardColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Upcoming shard list
// ─────────────────────────────────────────────────────────────

class _ShardList extends StatelessWidget {
  final List<ShardInfo> shards;
  final DateTime now;
  final bool Function(ShardInfo) isSkipped;
  final void Function(ShardInfo) onToggleSkip;

  const _ShardList({
    required this.shards,
    required this.now,
    required this.isSkipped,
    required this.onToggleSkip,
  });

  @override
  Widget build(BuildContext context) {
    if (shards.isEmpty) {
      return const Center(
        child: Text('No more shards upcoming',
            style: TextStyle(color: Colors.white24)),
      );
    }

    final widgets = <Widget>[];
    String? lastDay;

    for (final info in shards) {
      final dayLabel = _dayGroupLabel(info.date, now);
      if (dayLabel != lastDay) {
        if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 4));
        widgets.add(_DayHeader(dayLabel));
        lastDay = dayLabel;
      }
      widgets.add(isSkipped(info)
          ? _SkippedShardTile(
              info: info,
              onUndo: () => onToggleSkip(info),
            )
          : _ShardPanel(
              info: info,
              now: now,
              onSkip: () => onToggleSkip(info),
            ));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: widgets,
    );
  }
}

class _DayHeader extends StatelessWidget {
  final String label;
  const _DayHeader(this.label);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 0, 6),
        child: Text(label,
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 11,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
            )),
      );
}

// ─────────────────────────────────────────────────────────────
// Compact shard panel (list item — expanded, showing 3 rows)
// ─────────────────────────────────────────────────────────────

class _ShardPanel extends StatelessWidget {
  final ShardInfo info;
  final DateTime now;
  final VoidCallback onSkip;

  const _ShardPanel({
    required this.info,
    required this.now,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final shardColor = info.isRed ? const Color(0xFFE53935) : const Color(0xFF757575);
    final accentColor = _accent(info.realm);
    final anyLive = info.occurrences.any((o) {
      final p = _phaseOf(o, now);
      return p == _Phase.erupting || p == _Phase.active;
    });

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _bg(info.realm),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: shardColor, width: 3)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: location + skip button ───────────
            Row(
              children: [
                _ShardIcon(isActive: anyLive, color: shardColor, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${mapShortName[info.mapKey] ?? info.mapKey}'
                    ', ${realmShortName[info.realm] ?? info.realm}',
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onSkip,
                  icon: const Icon(Icons.check_circle_outline),
                  color: Colors.white24,
                  iconSize: 18,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(),
                  tooltip: 'Skip this shard',
                ),
              ],
            ),

            const SizedBox(height: 6),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 8),

            // ── Three occurrence rows ─────────────────────
            for (int i = 0; i < info.occurrences.length; i++)
              _OccurrenceRow(
                ordinal: i + 1,
                occ: info.occurrences[i],
                phase: _phaseOf(info.occurrences[i], now),
                shardColor: shardColor,
                now: now,
                showCountdown: false,
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Collapsed (skipped) shard tile
// ─────────────────────────────────────────────────────────────

class _SkippedShardTile extends StatelessWidget {
  final ShardInfo info;
  final VoidCallback onUndo;

  const _SkippedShardTile({required this.info, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final shardColor = info.isRed ? const Color(0xFFE53935) : const Color(0xFF757575);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _bg(info.realm).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border(
            left: BorderSide(color: shardColor.withValues(alpha: 0.25), width: 3)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.check_circle,
                color: shardColor.withValues(alpha: 0.35), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${mapShortName[info.mapKey] ?? info.mapKey}'
                ', ${realmShortName[info.realm] ?? info.realm}',
                style: const TextStyle(
                  color: Colors.white30,
                  fontSize: 13,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: Colors.white30,
                ),
              ),
            ),
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white38,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                textStyle: const TextStyle(fontSize: 11),
              ),
              child: const Text('Undo'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Shared widgets
// ─────────────────────────────────────────────────────────────

class _ShardIcon extends StatelessWidget {
  final bool isActive;
  final Color color;
  final double size;
  const _ShardIcon({
    required this.isActive,
    required this.color,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) =>
      Icon(isActive ? Icons.play_arrow : Icons.circle, color: color, size: size);
}

class _CountdownText extends StatelessWidget {
  final Duration remaining;
  final Color color;
  final bool large;
  const _CountdownText({
    required this.remaining,
    required this.color,
    required this.large,
  });

  @override
  Widget build(BuildContext context) => Text(
        _formatDuration(remaining),
        style: TextStyle(
          color: color,
          fontSize: large ? 30 : 13,
          fontWeight: large ? FontWeight.bold : FontWeight.normal,
          fontFeatures: large ? const [FontFeature.tabularFigures()] : null,
        ),
      );
}

// ─────────────────────────────────────────────────────────────
// Formatting helpers
// ─────────────────────────────────────────────────────────────

String _formatDuration(Duration d) {
  if (d.isNegative) return '0:00:00';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (h >= 24) return '${d.inDays}d ${h.remainder(24)}h';
  return '$h:$m:$s';
}

String _formatLocalTime(DateTime utc) {
  final t   = utc.toLocal();
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m   = t.minute.toString().padLeft(2, '0');
  return '$h12:$m ${t.hour >= 12 ? "PM" : "AM"}';
}

String _formatLocalDateTime(DateTime utc) {
  final t   = utc.toLocal();
  final now = DateTime.now();
  final diff = DateTime(t.year, t.month, t.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
  final time = _formatLocalTime(utc);
  if (diff == 0) return time;
  if (diff == 1) return 'Tomorrow, $time';
  const dn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const mn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
               'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${dn[t.weekday - 1]} ${t.day} ${mn[t.month - 1]}, $time';
}

String _dayGroupLabel(DateTime utc, DateTime now) {
  final t = utc.toLocal();
  final n = now.toLocal();
  final diff = DateTime(t.year, t.month, t.day)
      .difference(DateTime(n.year, n.month, n.day))
      .inDays;
  if (diff == 0) return 'TODAY';
  if (diff == 1) return 'TOMORROW';
  const dn = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  const mn = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
               'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
  return '${dn[t.weekday - 1]} ${t.day} ${mn[t.month - 1]}';
}
