import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Notifications and alerts settings. Loads from and saves to the Flask route
/// /api/settings/notifications. Every change is saved straight away.
/// (notifications_screen.dart is the inbox; this screen is only the settings.)
class NotificationSettingsScreen extends StatefulWidget {
  final Dio dio;

  const NotificationSettingsScreen({super.key, required this.dio});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _url = '/api/settings/notifications';

  static const _apptOptions = {
    '24h': '24 hours before',
    '1h': '1 hour before',
    '15m': '15 minutes before',
  };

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
        _error = 'Could not load notification settings.';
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Check your connection.')),
      );
    }
  }

  void _toggleAppointment(String code, bool on) {
    final current = List<String>.from(_s['appointment_reminders'] as List);
    final next = _apptOptions.keys
        .where((k) => k == code ? on : current.contains(k))
        .toList();
    _save('appointment_reminders', next);
  }

  // Bottom sheet with the heart rate limit for high priority alerts.
  void _openThresholds() {
    final c = AppColors.of(context);
    double v = (_s['heart_rate_max'] as num).toDouble();
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Alert thresholds',
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Alert me when heart rate is above ${v.round()} bpm',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
              _slider(
                c,
                Slider(
                  value: v,
                  min: 100,
                  max: 180,
                  divisions: 16,
                  label: '${v.round()} bpm',
                  onChanged: (x) => setSheet(() => v = x),
                  onChangeEnd: (x) => _save('heart_rate_max', x.round()),
                ),
              ),
            ],
          ),
        ),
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
          'Notifications & Alerts',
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
                  _sectionHeader(c, 'High Priority Medical Alerts'),
                  _highPriorityCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Medication and Pill Reminders'),
                  _pillCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Prescription Refill Reminder'),
                  _refillCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Care and Appointments'),
                  _careCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Sound and Alert Style'),
                  _soundCard(c),
                ],
              ),
            ),
    );
  }

  Widget _highPriorityCard(AppColors c) {
    return _card(c, [
      _switchRow(
        c,
        Icons.monitor_heart_outlined,
        'high_priority_alerts',
        'High priority medical alerts',
        'Immediate loud or vibrating alerts if your connected sensors detect abnormal readings.',
      ),
      InkWell(
        onTap: _openThresholds,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _iconTile(c, Icons.tune),
              const SizedBox(width: 12),
              Expanded(
                child: _titleBlock(
                  c,
                  'Alert thresholds',
                  'Heart rate above ${_s['heart_rate_max']} bpm',
                ),
              ),
              Icon(Icons.chevron_right, color: c.onSurfaceVariant, size: 18),
            ],
          ),
        ),
      ),
      _switchRow(
        c,
        Icons.alarm_on_outlined,
        'critical_alarms',
        'Critical alarms',
        'Sounds an alarm for abnormal readings, for example a heart rate above 120.',
      ),
    ]);
  }

  Widget _pillCard(AppColors c) {
    final custom = _s['reminder_interval'] == 'custom';
    final minutes = (_s['custom_interval_min'] as num).toDouble();
    return _card(c, [
      _switchRow(
        c,
        Icons.medication_outlined,
        'pill_reminders',
        'Pill reminders',
        'Reminds you when a dose is due.',
      ),
      _dropdownRow<Object>(
        c,
        Icons.snooze,
        'Snooze and re-alert interval',
        'Repeats the reminder until you tap Taken or Snooze.',
        'reminder_interval',
        const <Object, String>{
          5: 'Every 5 minutes',
          10: 'Every 10 minutes',
          15: 'Every 15 minutes',
          'custom': 'Custom',
        },
      ),
      if (custom) ...[
        _rowTitle(
          c,
          Icons.timer_outlined,
          'Custom interval',
          '${minutes.round()} min',
        ),
        _slider(
          c,
          Slider(
            value: minutes,
            min: 1,
            max: 120,
            divisions: 119,
            label: '${minutes.round()} min',
            onChanged: (v) =>
                setState(() => _s['custom_interval_min'] = v.round()),
            onChangeEnd: (v) => _save('custom_interval_min', v.round()),
          ),
        ),
      ],
    ]);
  }

  Widget _refillCard(AppColors c) {
    return _card(c, [
      _switchRow(
        c,
        Icons.local_pharmacy_outlined,
        'refill_reminder',
        'Prescription refill reminder',
        'Warns you before your medicine runs out.',
      ),
      _dropdownRow<int>(
        c,
        Icons.event_available_outlined,
        'Remind me when',
        null,
        'refill_days_left',
        const <int, String>{
          3: '3 days left',
          5: '5 days left',
          7: '7 days left',
        },
      ),
    ]);
  }

  Widget _careCard(AppColors c) {
    final chosen = List<String>.from(_s['appointment_reminders'] as List);
    return _card(c, [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            _iconTile(c, Icons.event_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: _titleBlock(
                c,
                'Doctor visits and telehealth calls',
                'Choose when to be reminded before each appointment.',
              ),
            ),
          ],
        ),
      ),
      for (final entry in _apptOptions.entries)
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: c.primary,
          checkColor: c.background,
          title: Text(
            entry.value,
            style: TextStyle(color: c.onSurface, fontSize: 13),
          ),
          value: chosen.contains(entry.key),
          onChanged: (on) => _toggleAppointment(entry.key, on ?? false),
        ),
      _switchRow(
        c,
        Icons.family_restroom,
        'caregiver_alerts',
        'Caregiver and family notification',
        'Alerts your family or caregiver contact if a dose is missed or a vital alert triggers.',
      ),
    ]);
  }

  Widget _soundCard(AppColors c) {
    return _card(c, [
      _dropdownRow<String>(
        c,
        Icons.music_note_outlined,
        'Alarm sound tone',
        null,
        'alarm_tone',
        const <String, String>{
          'gentle_chime': 'Gentle chime',
          'urgent_beep': 'Urgent beep',
          'clinical_siren': 'Clinical siren',
          'voice_announcement': 'Voice announcement',
        },
      ),
      _rowTitle(c, Icons.vibration, 'Vibration pattern', ''),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: c.onSurfaceVariant,
            selectedForegroundColor: c.background,
            selectedBackgroundColor: c.primary,
            side: BorderSide(color: c.surfaceContainerHighest),
            textStyle: const TextStyle(fontSize: 11),
          ),
          segments: const [
            ButtonSegment(value: 'standard', label: Text('Standard')),
            ButtonSegment(value: 'heartbeat', label: Text('Heartbeat')),
            ButtonSegment(value: 'continuous_pulse', label: Text('Continuous')),
          ],
          selected: {_s['vibration_pattern'] as String},
          onSelectionChanged: (v) => _save('vibration_pattern', v.first),
        ),
      ),
      const SizedBox(height: 8),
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

  // Icon, title and a value on the right (used above sliders and buttons).
  Widget _rowTitle(AppColors c, IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          _iconTile(c, icon),
          const SizedBox(width: 12),
          Expanded(child: _titleBlock(c, title, null)),
          if (value.isNotEmpty)
            Text(value, style: TextStyle(color: c.primary, fontSize: 11)),
        ],
      ),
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

  Widget _slider(AppColors c, Slider slider) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: c.primary,
        inactiveTrackColor: c.surfaceContainerHighest,
        thumbColor: c.primary,
        valueIndicatorColor: c.primary,
        valueIndicatorTextStyle: TextStyle(color: c.background),
      ),
      child: slider,
    );
  }
}
