import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'emergency_contacts_screen.dart';

/// Privacy and permissions settings. Loads from and saves to the Flask route
/// /api/settings/privacy. Every change is saved straight away.
/// The audit log page at the bottom of this file reads /api/audit-log.
class PrivacySettingsScreen extends StatefulWidget {
  final Dio dio;

  const PrivacySettingsScreen({super.key, required this.dio});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  static const _url = '/api/settings/privacy';

  Map<String, dynamic> _s = {}; // what the screen shows
  Map<String, dynamic> _saved = {}; // what the server has
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.dio.get(_url);
      final data = Map<String, dynamic>.from(res.data['settings']);
      if (!mounted) return;
      setState(() {
        _s = Map.from(data);
        _saved = Map.from(data);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load privacy settings.';
        _loading = false;
      });
    }
  }

  Future<void> _save(String key, dynamic value) async {
    setState(() => _s[key] = value);
    try {
      await widget.dio.put(_url, data: {key: value});
      _saved[key] = value is List ? List.from(value) : value;
    } catch (_) {
      if (!mounted) return;
      setState(() => _s[key] = _saved[key]); // put the old value back
      _message('Could not save. Check your connection.');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // What the primary doctor and clinic access allows.
  void _showPermissionDetails() {
    final c = AppColors.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceContainer,
        title: Text(
          'Permission details',
          style: TextStyle(
            color: c.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When access is granted, your primary healthcare providers can view:',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (final item in const [
              'Telemetry from your connected sensors',
              'Your prescription logs',
              'Your vitals, streaming in real time',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check, color: c.secondary, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(color: c.onSurface, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Text(
              'You can revoke access at any time with the switch.',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        iconTheme: IconThemeData(color: c.onSurface),
        title: Text(
          'Privacy & Permissions',
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionHeader(c, 'App Security'),
                  _card(c, [
                    _dropdownRow<String>(
                      c,
                      Icons.lock_clock,
                      'App lock timer',
                      'Prevents unauthorized viewing if your phone is left unattended in a clinic or room.',
                      'app_lock_timer',
                      const <String, String>{
                        'immediate': 'Immediately',
                        '1min': 'After 1 minute',
                        '5min': 'After 5 minutes',
                        'never': 'Never',
                      },
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Medical Data Sharing and Care Treatment'),
                  _sharingCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Analytics and Compliance'),
                  _complianceCard(c),
                ],
              ),
            ),
    );
  }

  Widget _sharingCard(AppColors c) {
    final granted = _s['doctor_access'] as bool;
    final caregiversOn = _s['caregiver_access'] as bool;
    return _card(c, [
      _switchRow(
        c,
        Icons.local_hospital_outlined,
        'doctor_access',
        'Primary doctor and clinic access',
        'Lets your primary healthcare providers view telemetry, prescription logs and vitals streaming in real time.',
      ),
      Row(
        children: [
          const SizedBox(width: 48),
          Text(
            granted ? 'Access granted' : 'Access revoked',
            style: TextStyle(color: c.primary, fontSize: 11),
          ),
          const Spacer(),
          TextButton(
            onPressed: _showPermissionDetails,
            child: Text(
              'Permission details',
              style: TextStyle(color: c.primary, fontSize: 12),
            ),
          ),
        ],
      ),
      _switchRow(
        c,
        Icons.emergency_outlined,
        'emergency_sharing',
        'Emergency telemetry sharing',
        'Automatically sends your recent heart rate and SpO2 data to first responders or the ER if an emergency or SOS is triggered.',
      ),
      _switchRow(
        c,
        Icons.family_restroom,
        'caregiver_access',
        'Caregivers and family contacts',
        'Turn on to add family members as your trusted contacts.',
      ),
      if (caregiversOn)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EmergencyContactsScreen(dio: widget.dio),
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: c.primary,
              side: BorderSide(color: c.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.contacts_outlined, size: 18),
            label: const Text('Manage emergency contacts'),
          ),
        ),
    ]);
  }

  Widget _complianceCard(AppColors c) {
    return _card(c, [
      InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => _AuditLogScreen(dio: widget.dio)),
        ),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _iconTile(c, Icons.fact_check_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: _titleBlock(
                  c,
                  'HIPAA access and audit logs',
                  'See which clinic or doctor viewed or downloaded your records.',
                ),
              ),
              Icon(Icons.chevron_right, color: c.onSurfaceVariant, size: 18),
            ],
          ),
        ),
      ),
      _switchRow(
        c,
        Icons.science_outlined,
        'research_sharing',
        'Anonymized research and AI telemetry',
        'Opt in or out of sharing anonymized vital patterns to help improve the diagnostic AI.',
      ),
    ]);
  }

  // ---------- shared pieces, styled like account_settings_screen.dart ----------

  Widget _sectionHeader(AppColors c, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: c.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _card(AppColors c, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _iconTile(AppColors c, IconData icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: c.secondary, size: 18),
    );
  }

  Widget _titleBlock(AppColors c, String title, String? subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: c.onSurface,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _switchRow(
    AppColors c,
    IconData icon,
    String key,
    String title,
    String subtitle,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _iconTile(c, icon),
          const SizedBox(width: 12),
          Expanded(child: _titleBlock(c, title, subtitle)),
          const SizedBox(width: 8),
          Switch(
            value: _s[key] as bool,
            activeTrackColor: c.primary,
            onChanged: (v) => _save(key, v),
          ),
        ],
      ),
    );
  }

  Widget _dropdownRow<T extends Object>(
    AppColors c,
    IconData icon,
    String title,
    String? subtitle,
    String key,
    Map<T, String> options,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(c, icon),
              const SizedBox(width: 12),
              Expanded(child: _titleBlock(c, title, subtitle)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: DropdownButton<T>(
              value: _s[key] as T,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              dropdownColor: c.surfaceContainerHigh,
              iconEnabledColor: c.primary,
              style: TextStyle(color: c.onSurface, fontSize: 13),
              items: [
                for (final e in options.entries)
                  DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) _save(key, v);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// List of every time a clinic or doctor viewed or downloaded your records.
class _AuditLogScreen extends StatefulWidget {
  final Dio dio;

  const _AuditLogScreen({required this.dio});

  @override
  State<_AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<_AuditLogScreen> {
  List<Map<String, dynamic>> _entries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.dio.get('/api/audit-log');
      final list = (res.data['entries'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _entries = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load the audit log.';
        _loading = false;
      });
    }
  }

  // Example: 25 Oct 2026, 10:15 AM (in the phone's own time zone)
  String _formatTime(String iso) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final d = DateTime.parse(iso).toLocal();
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day} ${months[d.month - 1]} ${d.year}, $hour:$minute $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        iconTheme: IconThemeData(color: c.onSurface),
        title: Text(
          'Access Audit Log',
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : _entries.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.fact_check_outlined, color: c.primary, size: 36),
                    const SizedBox(height: 12),
                    Text(
                      'No access recorded yet',
                      style: TextStyle(
                        color: c.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'When a clinic or doctor views or downloads your records, it will appear here with the time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _entries.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final e = _entries[i];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${e['actor']} ${e['action']} ${e['item']}',
                          style: TextStyle(
                            color: c.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatTime(e['at'] as String),
                          style: TextStyle(
                            color: c.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
