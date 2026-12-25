import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Connected sensors. Settings come from /api/settings/sensors and the paired
/// devices from /api/devices. A device shows "Not reported" for battery, signal
/// and readings until the phone's Bluetooth code (or Postman while testing)
/// sends them with PUT /api/devices/<id>.
class ConnectedDevicesScreen extends StatefulWidget {
  final Dio dio;

  const ConnectedDevicesScreen({super.key, required this.dio});

  @override
  State<ConnectedDevicesScreen> createState() => _ConnectedDevicesScreenState();
}

class _ConnectedDevicesScreenState extends State<ConnectedDevicesScreen> {
  static const _url = '/api/settings/sensors';

  static const _typeNames = {
    'watch': 'Smartwatch or fitness tracker',
    'cgm': 'Continuous glucose monitor',
    'bp': 'Blood pressure monitor',
  };

  Map<String, dynamic> _s = {}; // sensor settings shown on screen
  Map<String, dynamic> _saved = {}; // sensor settings the server has
  List<Map<String, dynamic>> _devices = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _asDevices(dynamic list) =>
      (list as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        widget.dio.get(_url),
        widget.dio.get('/api/devices'),
      ]);
      final data = Map<String, dynamic>.from(res[0].data['settings']);
      final devices = _asDevices(res[1].data['devices']);
      if (!mounted) return;
      setState(() {
        _s = Map.from(data);
        _saved = Map.from(data);
        _devices = devices;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load connected devices.';
        _loading = false;
      });
    }
  }

  Future<void> _reloadDevices() async {
    final res = await widget.dio.get('/api/devices');
    if (!mounted) return;
    setState(() => _devices = _asDevices(res.data['devices']));
  }

  Future<void> _save(String key, dynamic value) async {
    setState(() => _s[key] = value);
    try {
      await widget.dio.put(_url, data: {key: value});
      _saved[key] = value;
    } catch (_) {
      if (!mounted) return;
      setState(() => _s[key] = _saved[key]); // put the old value back
      _message('Could not save. Check your connection.');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Shows the server's own message (for example "name must be 1 to 40
  // characters") when there is one.
  String _errorText(Object e, String fallback) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] is String)
        return data['error'] as String;
    }
    return fallback;
  }

  // ---------- actions ----------

  Future<void> _pairDevice() async {
    final c = AppColors.of(context);
    final nameCtl = TextEditingController();
    String type = 'watch';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: c.surfaceContainer,
          title: _dialogTitle(c, 'Pair new device'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: type,
                isExpanded: true,
                dropdownColor: c.surfaceContainerHigh,
                iconEnabledColor: c.primary,
                style: TextStyle(color: c.onSurface, fontSize: 13),
                items: [
                  for (final e in _typeNames.entries)
                    DropdownMenuItem<String>(
                      value: e.key,
                      child: Text(e.value),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setDialog(() => type = v);
                },
              ),
              TextField(
                controller: nameCtl,
                maxLength: 40,
                style: TextStyle(color: c.onSurface),
                decoration: InputDecoration(
                  hintText: 'Device name, for example Fitbit Charge',
                  hintStyle: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ],
          ),
          actions: [
            _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
            _dialogButton(c, 'Pair', () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.dio.post(
        '/api/devices',
        data: {'type': type, 'name': nameCtl.text.trim()},
      );
      await _reloadDevices();
    } catch (e) {
      if (mounted) _message(_errorText(e, 'Could not pair the device.'));
    }
  }

  Future<void> _removeDevice(Map<String, dynamic> device) async {
    final c = AppColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceContainer,
        title: _dialogTitle(c, 'Remove device'),
        content: Text(
          'Remove ${device['name']} from your connected devices?',
          style: TextStyle(color: c.onSurface, fontSize: 13),
        ),
        actions: [
          _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
          _dialogButton(c, 'Remove', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.dio.delete('/api/devices/${device['id']}');
      await _reloadDevices();
    } catch (e) {
      if (mounted) _message(_errorText(e, 'Could not remove the device.'));
    }
  }

  // The "manual test" for a blood pressure monitor: type in the reading.
  Future<void> _enterBpReading(Map<String, dynamic> device) async {
    final c = AppColors.of(context);
    final sysCtl = TextEditingController();
    final diaCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceContainer,
        title: _dialogTitle(c, 'Manual blood pressure test'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter the reading shown on your monitor.',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
            TextField(
              controller: sysCtl,
              keyboardType: TextInputType.number,
              style: TextStyle(color: c.onSurface),
              decoration: InputDecoration(
                labelText: 'Systolic (top number)',
                labelStyle: TextStyle(color: c.onSurfaceVariant),
              ),
            ),
            TextField(
              controller: diaCtl,
              keyboardType: TextInputType.number,
              style: TextStyle(color: c.onSurface),
              decoration: InputDecoration(
                labelText: 'Diastolic (bottom number)',
                labelStyle: TextStyle(color: c.onSurfaceVariant),
              ),
            ),
          ],
        ),
        actions: [
          _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
          _dialogButton(c, 'Save', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final sys = int.tryParse(sysCtl.text.trim());
    final dia = int.tryParse(diaCtl.text.trim());
    if (sys == null || dia == null) {
      _message('Enter both numbers as whole numbers.');
      return;
    }
    try {
      await widget.dio.put(
        '/api/devices/${device['id']}',
        data: {
          'reading': {'systolic': sys, 'diastolic': dia},
        },
      );
      await _reloadDevices();
    } catch (e) {
      if (mounted) _message(_errorText(e, 'Could not save the reading.'));
    }
  }

  // Calibrate a CGM with a finger-prick blood sugar value.
  Future<void> _calibrate() async {
    final cgms = _devices.where((d) => d['type'] == 'cgm').toList();
    if (cgms.isEmpty) {
      _message('Pair a continuous glucose monitor first.');
      return;
    }
    final c = AppColors.of(context);
    final valueCtl = TextEditingController();
    String id = cgms.first['id'] as String;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: c.surfaceContainer,
          title: _dialogTitle(c, 'Calibrate sensor'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your finger-prick blood sugar value to recalibrate the CGM.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
              if (cgms.length > 1)
                DropdownButton<String>(
                  value: id,
                  isExpanded: true,
                  dropdownColor: c.surfaceContainerHigh,
                  iconEnabledColor: c.primary,
                  style: TextStyle(color: c.onSurface, fontSize: 13),
                  items: [
                    for (final d in cgms)
                      DropdownMenuItem<String>(
                        value: d['id'] as String,
                        child: Text(d['name'] as String),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialog(() => id = v);
                  },
                ),
              TextField(
                controller: valueCtl,
                keyboardType: TextInputType.number,
                style: TextStyle(color: c.onSurface),
                decoration: InputDecoration(
                  labelText: 'Blood sugar (mg/dL)',
                  labelStyle: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
            ],
          ),
          actions: [
            _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
            _dialogButton(c, 'Calibrate', () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final value = int.tryParse(valueCtl.text.trim());
    if (value == null) {
      _message('Enter the blood sugar value as a whole number.');
      return;
    }
    try {
      await widget.dio.post(
        '/api/devices/$id/calibrate',
        data: {'glucose_mg_dl': value},
      );
      await _reloadDevices();
      if (mounted) _message('Calibration saved.');
    } catch (e) {
      if (mounted) _message(_errorText(e, 'Could not save the calibration.'));
    }
  }

  // ---------- screen ----------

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
          'Connected Devices',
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
                  _sectionHeader(c, 'Active Sensors'),
                  if (_devices.isEmpty)
                    _card(c, [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'No devices paired yet. Use Pair new device below to add a smartwatch, glucose monitor or blood pressure monitor.',
                          style: TextStyle(
                            color: c.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ])
                  else
                    for (final d in _devices) _deviceCard(c, d),
                  const SizedBox(height: 4),
                  _sectionHeader(c, 'Hardware Controls and Sync'),
                  _card(c, [
                    _switchRow(
                      c,
                      Icons.sync,
                      'auto_sync',
                      'Background auto sync',
                      'Keeps polling your sensors over Bluetooth Low Energy, even when the app is minimized.',
                    ),
                    _switchRow(
                      c,
                      Icons.battery_alert_outlined,
                      'low_battery_warning',
                      'Low battery warning',
                      'Sends a phone notification when a connected sensor battery drops below 15%.',
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Device Management'),
                  _card(c, [
                    _actionRow(
                      c,
                      Icons.bluetooth_searching,
                      'Pair new device',
                      'Add a smartwatch, glucose monitor or blood pressure monitor.',
                      'Pair new device',
                      Icons.add,
                      _pairDevice,
                    ),
                    _actionRow(
                      c,
                      Icons.tune,
                      'Calibrate sensors',
                      'Type in a finger-prick blood sugar value to recalibrate a CGM.',
                      'Calibrate sensors',
                      Icons.edit_note,
                      _calibrate,
                    ),
                  ]),
                ],
              ),
            ),
    );
  }

  Widget _deviceCard(AppColors c, Map<String, dynamic> d) {
    final type = d['type'] as String;
    final connected = d['status'] == 'connected';
    final lastSync = d['last_sync'] as String?;
    final battery = d['battery'] as int?;

    final List<Widget> details = [];
    if (type == 'watch') {
      details.add(
        _detail(
          c,
          'Battery',
          battery == null
              ? 'Not reported'
              : battery < 15
              ? '$battery% (low)'
              : '$battery%',
        ),
      );
    } else if (type == 'cgm') {
      final reading = d['reading'] as int?;
      final days = _daysLeft(d['expires_at'] as String?);
      final signal = d['signal'] as String?;
      final cal = d['last_calibration'] as Map?;
      details.addAll([
        _detail(
          c,
          'Real-time reading',
          reading == null ? 'No reading yet' : '$reading mg/dL',
        ),
        _detail(
          c,
          'Sensor expires',
          days == null
              ? 'Not reported'
              : days < 0
              ? 'Expired'
              : days == 0
              ? 'Today'
              : days == 1
              ? 'In 1 day'
              : 'In $days days',
        ),
        _detail(
          c,
          'Signal strength',
          signal == null
              ? 'Not reported'
              : signal[0].toUpperCase() + signal.substring(1),
        ),
        if (cal != null)
          _detail(
            c,
            'Last calibration',
            '${cal['glucose_mg_dl']} mg/dL, ${_formatTime(cal['at'] as String)}',
          ),
      ]);
    } else {
      final r = d['reading'] as Map?;
      details.add(
        _detail(
          c,
          'Last reading',
          r == null
              ? 'No reading yet'
              : '${r['systolic']}/${r['diastolic']} mmHg',
        ),
      );
    }
    details.add(
      _detail(
        c,
        'Last sync',
        lastSync == null ? 'Not synced yet' : _formatTime(lastSync),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(
                c,
                type == 'watch'
                    ? Icons.watch_outlined
                    : type == 'cgm'
                    ? Icons.bloodtype_outlined
                    : Icons.monitor_heart_outlined,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _titleBlock(c, d['name'] as String, _typeNames[type]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  connected ? 'Connected' : 'Offline',
                  style: TextStyle(
                    color: connected ? c.secondary : c.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: c.onSurfaceVariant),
                color: c.surfaceContainerHigh,
                onSelected: (_) => _removeDevice(d),
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    value: 'remove',
                    child: Text(
                      'Remove device',
                      style: TextStyle(color: c.onSurface, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(children: details),
          ),
          if (type == 'watch') ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 2),
              child: Text(
                'STREAMING METRICS',
                style: TextStyle(
                  color: c.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            _miniSwitch(c, 'sync_heart_rate', 'Heart rate sync'),
            _miniSwitch(c, 'sync_spo2', 'SpO2 sync'),
            _miniSwitch(c, 'sync_sleep', 'Sleep data sync'),
          ],
          if (type == 'bp')
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 8),
              child: OutlinedButton.icon(
                onPressed: () => _enterBpReading(d),
                style: _pillButton(c),
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Manual test'),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- helpers ----------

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

  // Whole days from today until the sensor expires (negative if it already has).
  int? _daysLeft(String? iso) {
    if (iso == null) return null;
    final end = DateTime.tryParse(iso);
    if (end == null) return null;
    final now = DateTime.now();
    return DateTime(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  ButtonStyle _pillButton(AppColors c) {
    return OutlinedButton.styleFrom(
      foregroundColor: c.primary,
      side: BorderSide(color: c.primary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );
  }

  Widget _dialogTitle(AppColors c, String text) {
    return Text(
      text,
      style: TextStyle(
        color: c.onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _dialogButton(AppColors c, String text, VoidCallback onPressed) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: c.primary),
      child: Text(text),
    );
  }

  Widget _detail(AppColors c, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: c.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniSwitch(AppColors c, String key, String title) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(color: c.onSurface, fontSize: 12),
          ),
        ),
        Switch(
          value: _s[key] as bool,
          activeTrackColor: c.primary,
          onChanged: (v) => _save(key, v),
        ),
      ],
    );
  }

  Widget _actionRow(
    AppColors c,
    IconData icon,
    String title,
    String subtitle,
    String buttonLabel,
    IconData buttonIcon,
    VoidCallback onPressed,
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
          OutlinedButton.icon(
            onPressed: onPressed,
            style: _pillButton(c),
            icon: Icon(buttonIcon, size: 18),
            label: Text(buttonLabel),
          ),
        ],
      ),
    );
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
}
