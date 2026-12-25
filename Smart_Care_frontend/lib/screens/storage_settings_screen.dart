import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme/app_colors.dart';

/// Storage and offline data. The switches and the retention period are saved
/// at /api/settings/storage. The sizes are measured on this phone:
///  - scans and PDFs: image and PDF files in the app's cache folder
///  - telemetry: files in a "telemetry" folder in the app's support folder
///    (empty until the sensor sync code starts writing there)
class StorageSettingsScreen extends StatefulWidget {
  final Dio dio;

  const StorageSettingsScreen({super.key, required this.dio});

  @override
  State<StorageSettingsScreen> createState() => _StorageSettingsScreenState();
}

class _StorageSettingsScreenState extends State<StorageSettingsScreen> {
  static const _url = '/api/settings/storage';
  static const _scanTypes = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
    'gif',
    'pdf',
  };

  Map<String, dynamic> _s = {}; // what the screen shows
  Map<String, dynamic> _saved = {}; // what the server has
  bool _loading = true;
  String? _error;
  bool _busy = false; // cleaning or exporting

  bool _sizesAvailable = true;
  int _scanBytes = 0;
  int _telemetryBytes = 0;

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
      _measure();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load storage settings.';
        _loading = false;
      });
    }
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

  // Shows the server's own message when there is one, even for a download.
  String _errorText(Object e, String fallback) {
    if (e is DioException) {
      var data = e.response?.data;
      if (data is List<int>) {
        try {
          data = jsonDecode(utf8.decode(data));
        } catch (_) {}
      }
      if (data is Map && data['error'] is String) {
        return data['error'] as String;
      }
    }
    return fallback;
  }

  // ---------- measuring storage on this phone ----------

  Future<List<File>> _scanFiles() async {
    final dir = await getTemporaryDirectory();
    final files = <File>[];
    try {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        final path = e.path.toLowerCase();
        final dot = path.lastIndexOf('.');
        if (dot != -1 && _scanTypes.contains(path.substring(dot + 1))) {
          files.add(e);
        }
      }
    } catch (_) {}
    return files;
  }

  Future<Directory> _telemetryDir() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}telemetry');
  }

  Future<void> _measure() async {
    if (kIsWeb) {
      setState(() => _sizesAvailable = false);
      return;
    }
    try {
      var scans = 0;
      for (final f in await _scanFiles()) {
        try {
          scans += await f.length();
        } catch (_) {}
      }
      var telemetry = 0;
      final dir = await _telemetryDir();
      if (await dir.exists()) {
        await for (final e in dir.list(recursive: true, followLinks: false)) {
          if (e is File) {
            try {
              telemetry += await e.length();
            } catch (_) {}
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _scanBytes = scans;
        _telemetryBytes = telemetry;
        _sizesAvailable = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _sizesAvailable = false);
    }
  }

  String _formatBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    if (b < 1024 * 1024 * 1024) {
      return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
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

  // ---------- actions ----------

  Future<void> _cleanImageCache() async {
    final c = AppColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceContainer,
        title: _dialogTitle(c, 'Clean image cache'),
        content: Text(
          'This removes the scan images and PDFs cached on this phone (${_formatBytes(_scanBytes)}). Prescription results already saved in your account are not affected.',
          style: TextStyle(color: c.onSurface, fontSize: 13),
        ),
        actions: [
          _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
          _dialogButton(c, 'Clean', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    var freed = 0;
    try {
      for (final f in await _scanFiles()) {
        try {
          final size = await f.length();
          await f.delete();
          freed += size;
        } catch (_) {}
      }
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await _measure();
      if (mounted) _message('Freed ${_formatBytes(freed)}.');
    } catch (_) {
      if (mounted) _message('Could not clean the image cache.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBundle() async {
    final c = AppColors.of(context);
    final pw1 = TextEditingController();
    final pw2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceContainer,
        title: _dialogTitle(c, 'Export offline record bundle'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Creates an encrypted zip with your profile, settings, paired devices and access log. You need this password to open it, and it cannot be recovered.',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
              TextField(
                controller: pw1,
                obscureText: true,
                maxLength: 64,
                style: TextStyle(color: c.onSurface),
                decoration: InputDecoration(
                  labelText: 'Password (at least 8 characters)',
                  labelStyle: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
              TextField(
                controller: pw2,
                obscureText: true,
                maxLength: 64,
                style: TextStyle(color: c.onSurface),
                decoration: InputDecoration(
                  labelText: 'Repeat password',
                  labelStyle: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        actions: [
          _dialogButton(c, 'Cancel', () => Navigator.pop(ctx, false)),
          _dialogButton(c, 'Export', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (pw1.text.length < 8) {
      _message('The password needs at least 8 characters.');
      return;
    }
    if (pw1.text != pw2.text) {
      _message('The two passwords do not match.');
      return;
    }

    setState(() => _busy = true);
    try {
      final res = await widget.dio.post<List<int>>(
        '/api/export-bundle',
        data: {'password': pw1.text},
        options: Options(responseType: ResponseType.bytes),
      );
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}${Platform.pathSeparator}smart_care_records.zip',
      );
      await file.writeAsBytes(res.data!);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: 'Smart Care records'),
      );
    } catch (e) {
      if (mounted) _message(_errorText(e, 'Could not export your records.'));
    } finally {
      if (mounted) setState(() => _busy = false);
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
          'Storage & Offline Data',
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
                  _sectionHeader(c, 'Storage Usage Breakdown'),
                  _usageCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Offline Data Management'),
                  _offlineCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Storage Cleanup Actions'),
                  _card(c, [
                    _actionRow(
                      c,
                      Icons.cleaning_services_outlined,
                      'Clean image cache',
                      'Frees up space by removing cached scan images and PDFs.',
                      'Clean image cache',
                      Icons.delete_sweep_outlined,
                      _sizesAvailable && !_busy ? _cleanImageCache : null,
                    ),
                    _actionRow(
                      c,
                      Icons.inventory_2_outlined,
                      'Export offline record bundle',
                      'Exports your records as an encrypted zip package.',
                      'Export offline record bundle',
                      Icons.ios_share,
                      _busy ? null : _exportBundle,
                    ),
                  ]),
                ],
              ),
            ),
    );
  }

  Widget _usageCard(AppColors c) {
    final total = _scanBytes + _telemetryBytes;
    return _card(c, [
      _meterRow(
        c,
        Icons.document_scanner_outlined,
        'Prescription scans and PDFs',
        'Space taken by scanned medical reports, X-rays and prescription PDFs cached on this phone for offline viewing.',
        _scanBytes,
        total,
      ),
      _meterRow(
        c,
        Icons.monitor_heart_outlined,
        'Cached vitals and telemetry history',
        'Stores raw background vital sync data and the app cache database.',
        _telemetryBytes,
        total,
      ),
      if (!_sizesAvailable)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Storage sizes are not available on this device.',
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
        ),
    ]);
  }

  Widget _offlineCard(AppColors c) {
    final updated = _s['offline_last_updated'] as String?;
    return _card(c, [
      _switchRow(
        c,
        Icons.cloud_off_outlined,
        'offline_sync',
        'Offline data sync',
        'Keeps your records and recent readings on this phone so you can view them without internet.',
      ),
      Padding(
        padding: const EdgeInsets.only(left: 48, bottom: 4),
        child: Text(
          updated == null
              ? 'Last updated: not updated yet'
              : 'Last updated: ${_formatTime(updated)}',
          style: TextStyle(color: c.primary, fontSize: 11),
        ),
      ),
      _dropdownRow<int>(
        c,
        Icons.history,
        'Retention period for raw telemetry',
        'Controls how long high-frequency sensor readings are kept on this phone.',
        'retention_days',
        const <int, String>{
          7: 'Keep last 7 days',
          14: 'Keep last 14 days',
          30: 'Keep last 30 days',
          90: 'Keep last 90 days',
        },
      ),
    ]);
  }

  // ---------- helpers ----------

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

  // Title and size on one line, with a bar showing its share of the total.
  Widget _meterRow(
    AppColors c,
    IconData icon,
    String title,
    String subtitle,
    int bytes,
    int total,
  ) {
    final share = total == 0 ? 0.0 : bytes / total;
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
              const SizedBox(width: 8),
              Text(
                _sizesAvailable ? _formatBytes(bytes) : 'N/A',
                style: TextStyle(
                  color: c.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              backgroundColor: c.surfaceContainerHigh,
              color: c.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionRow(
    AppColors c,
    IconData icon,
    String title,
    String subtitle,
    String buttonLabel,
    IconData buttonIcon,
    VoidCallback? onPressed,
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
            style: OutlinedButton.styleFrom(
              foregroundColor: c.primary,
              side: BorderSide(color: c.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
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
