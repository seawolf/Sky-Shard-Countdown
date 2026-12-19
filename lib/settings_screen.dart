import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

// ─────────────────────────────────────────────────────────────
// Preference helpers
// ─────────────────────────────────────────────────────────────

const _keyAutoStart       = 'auto_start_enabled';
const _keyPersistentNotif = 'persistent_notif_enabled';
const _keyCapeColour      = 'cape_colour_idx'; // 0-11

Future<bool> getAutoStart() async =>
    ((await SharedPreferences.getInstance()).getBool(_keyAutoStart) ?? false);
Future<void> setAutoStart(bool v) async =>
    (await SharedPreferences.getInstance()).setBool(_keyAutoStart, v);

Future<bool> getPersistentNotif() async =>
    ((await SharedPreferences.getInstance()).getBool(_keyPersistentNotif) ?? false);
Future<void> setPersistentNotif(bool v) async =>
    (await SharedPreferences.getInstance()).setBool(_keyPersistentNotif, v);

Future<int> getCapeColour() async =>
    ((await SharedPreferences.getInstance()).getInt(_keyCapeColour) ?? 11); // 11 = White
Future<void> setCapeColour(int v) async =>
    (await SharedPreferences.getInstance()).setInt(_keyCapeColour, v);

// ─────────────────────────────────────────────────────────────
// Cape colour definitions (12 colours, index 0-11)
// Icon index = colour index directly.
// ─────────────────────────────────────────────────────────────

const _capeColours = [
  (name: 'Tan',      asset: 'assets/cape_icons/c0_tan.png'),       // 0
  (name: 'Sky Blue', asset: 'assets/cape_icons/c1_skyblue.png'),   // 1
  (name: 'Orange',   asset: 'assets/cape_icons/c2_orange.png'),    // 2
  (name: 'Gold',     asset: 'assets/cape_icons/c3_gold.png'),      // 3
  (name: 'Red',      asset: 'assets/cape_icons/c4_red.png'),       // 4
  (name: 'Lime',     asset: 'assets/cape_icons/c5_lime.png'),      // 5
  (name: 'Teal',     asset: 'assets/cape_icons/c6_teal.png'),      // 6
  (name: 'Blue',     asset: 'assets/cape_icons/c7_blue.png'),      // 7
  (name: 'Purple',   asset: 'assets/cape_icons/c8_purple.png'),    // 8
  (name: 'Pink',     asset: 'assets/cape_icons/c9_pink.png'),      // 9
  (name: 'Charcoal', asset: 'assets/cape_icons/c10_charcoal.png'), // 10
  (name: 'White',    asset: 'assets/cape_icons/c11_white.png'),    // 11
];

const _iconChannel = MethodChannel('sky_shard_countdown/icon');

// ─────────────────────────────────────────────────────────────
// SettingsScreen
// ─────────────────────────────────────────────────────────────

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _autoStart       = false;
  bool _persistentNotif = false;
  int  _capeIdx         = 11;   // currently applied colour index
  bool _loading         = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final auto  = await getAutoStart();
    final notif = await getPersistentNotif();
    final cape  = await getCapeColour();
    if (mounted) {
      setState(() {
        _autoStart       = auto;
        _persistentNotif = notif;
        _capeIdx         = cape;
        _loading         = false;
      });
    }
  }

  Future<void> _selectCape(int idx) async {
    if (idx == _capeIdx) return;
    final prev = _capeIdx;
    setState(() => _capeIdx = idx);
    await setCapeColour(idx);
    try {
      await _iconChannel.invokeMethod('setIcon', {
        'prevIdx': prev,
        'newIdx':  idx,
      });
    } catch (_) {
      // Silently ignore on emulator / test builds
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Icon updated to ${_capeColours[idx].name}.'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0D1A),
        iconTheme: const IconThemeData(color: Colors.white70),
        title: const Text('Settings', style: TextStyle(color: Colors.white70)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [

                // ── Notifications ───────────────────────────────────────
                _SectionHeader('Notifications'),
                _SettingsTile(
                  icon: Icons.notifications_active,
                  title: 'Reschedule reminders now',
                  subtitle: 'Schedules 1-hour and 5-minute alerts for the next 7 days',
                  onTap: () async {
                    await scheduleShardNotifications();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Reminders scheduled for 7 days.')),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                _SettingsTile(
                  icon: Icons.science_outlined,
                  title: 'Send test notification',
                  subtitle: 'Fires an instant notification using real upcoming shard data',
                  onTap: () async {
                    await showTestNotification();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Test notification sent.')),
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  tileColor: const Color(0xFF1A1A2E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  activeThumbColor: const Color(0xFFE53935),
                  secondary: const Icon(Icons.push_pin_outlined, color: Colors.white54),
                  title: const Text('Persistent shard notification',
                      style: TextStyle(color: Colors.white70)),
                  subtitle: const Text(
                    'Keeps a live shard status in your notification shade at all times.',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                  value: _persistentNotif,
                  onChanged: (v) async {
                    setState(() => _persistentNotif = v);
                    await setPersistentNotif(v);
                    if (v) {
                      await updatePersistentNotification();
                    } else {
                      await cancelPersistentNotification();
                    }
                  },
                ),

                const SizedBox(height: 20),

                // ── App Icon ────────────────────────────────────────────
                _SectionHeader('App Icon'),
                _InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Live preview — shows the actual launcher icon
                      Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: ClipRRect(
                            key: ValueKey(_capeIdx),
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(
                              _capeColours[_capeIdx].asset,
                              width: 96,
                              height: 96,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: Text(
                          _capeColours[_capeIdx].name,
                          style: const TextStyle(color: Colors.white38, fontSize: 12),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Icon grid
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _capeColours.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                        itemBuilder: (context, i) => _CapeIconTile(
                          asset:    _capeColours[i].asset,
                          name:     _capeColours[i].name,
                          selected: _capeIdx == i,
                          onTap:    () => _selectCape(i),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── Startup ─────────────────────────────────────────────
                _SectionHeader('Startup'),
                SwitchListTile(
                  tileColor: const Color(0xFF1A1A2E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  activeThumbColor: const Color(0xFFE53935),
                  secondary: const Icon(Icons.power_settings_new, color: Colors.white54),
                  title: const Text('Start on device boot',
                      style: TextStyle(color: Colors.white70)),
                  subtitle: const Text(
                    'Reschedules notifications automatically after the device restarts.',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                  value: _autoStart,
                  onChanged: (v) async {
                    setState(() => _autoStart = v);
                    await setAutoStart(v);
                  },
                ),

                const SizedBox(height: 24),

                // ── About ────────────────────────────────────────────────
                _SectionHeader('About & Updating'),
                const _InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Schedule logic',
                          style: TextStyle(
                              color: Colors.white70, fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text(
                        'The shard schedule is calculated locally — a Dart port of the '
                        'open-source sky-shards TypeScript logic.\n\nIf TGC changes the '
                        'schedule, see CLAUDE.md in the project root for update instructions.',
                        style: TextStyle(color: Colors.white38, fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const _InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Timezone',
                          style: TextStyle(
                              color: Colors.white70, fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text(
                        'All times are shown in your device\'s local timezone.\n'
                        'The schedule is computed in America/Los_Angeles (Sky server time), '
                        'then converted for display.',
                        style: TextStyle(color: Colors.white38, fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const _InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('What is not included',
                          style: TextStyle(
                              color: Colors.white70, fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text(
                        'Remote overrides (special event shards, date-specific corrections) '
                        'from the sky-shards live spreadsheet are not fetched. '
                        'The app shows the standard repeating schedule only.',
                        style: TextStyle(color: Colors.white38, fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Icon grid tile — shows the actual icon PNG
// ─────────────────────────────────────────────────────────────

class _CapeIconTile extends StatelessWidget {
  final String asset;
  final String name;
  final bool selected;
  final VoidCallback onTap;
  const _CapeIconTile({
    required this.asset, required this.name,
    required this.selected, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: name,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: Colors.white, width: 2.5)
                : Border.all(color: Colors.white12, width: 1),
            boxShadow: selected
                ? [const BoxShadow(
                    color: Colors.white24,
                    blurRadius: 6, spreadRadius: 1)]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              children: [
                Image.asset(asset, fit: BoxFit.cover),
                if (selected)
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0x33FFFFFF)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Shared UI widgets
// ─────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Text(title.toUpperCase(),
        style: const TextStyle(
          color: Colors.white38, fontSize: 11,
          letterSpacing: 1.2, fontWeight: FontWeight.bold,
        )),
  );
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _SettingsTile({
    required this.icon, required this.title,
    required this.subtitle, required this.onTap,
  });
  @override
  Widget build(BuildContext context) => ListTile(
    tileColor: const Color(0xFF1A1A2E),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    leading: Icon(icon, color: Colors.white54),
    title: Text(title, style: const TextStyle(color: Colors.white70)),
    subtitle: Text(subtitle,
        style: const TextStyle(color: Colors.white38, fontSize: 12)),
    trailing: const Icon(Icons.chevron_right, color: Colors.white24),
    onTap: onTap,
  );
}

class _InfoCard extends StatelessWidget {
  final Widget child;
  const _InfoCard({required this.child});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF1A1A2E),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}
