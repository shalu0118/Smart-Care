import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/theme_notifier.dart';
import '../services/accessibility_service.dart';

/// Accessibility settings. Loads from and saves to the Flask route
/// /api/settings/accessibility (the login token says whose settings).
/// Every change is saved straight away and shared with the whole app through
/// ThemeNotifier. The Test buttons use AccessibilityService.
class AccessibilityScreen extends StatefulWidget {
  final Dio dio;

  const AccessibilityScreen({super.key, required this.dio});

  @override
  State<AccessibilityScreen> createState() => _AccessibilityScreenState();
}

class _AccessibilityScreenState extends State<AccessibilityScreen> {
  static const _ttsSpeeds = [0.5, 1.0, 1.5, 2.0];
  static const _url = '/api/settings/accessibility';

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
      _apply();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load accessibility settings.';
        _loading = false;
      });
    }
  }

  // Shares every accessibility setting with the whole app.
  void _apply() {
    context.read<ThemeNotifier>().setAccessibility(
      textScale: (_s['text_scale'] as num).toDouble(),
      highContrast: _s['high_contrast'] as bool,
      voiceGuidance: _s['voice_guidance'] as bool,
      audioReadout: _s['audio_readout'] as bool,
      ttsSpeed: (_s['tts_speed'] as num).toDouble(),
      screenFlashAlerts: _s['screen_flash_alerts'] as bool,
      hapticIntensity: _s['haptic_intensity'] as String,
    );
  }

  // ---------- test buttons ----------

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _testVoice() async {
    try {
      await AccessibilityService.instance.speak(
        'This is how Smart Care will read out text.',
        (_s['tts_speed'] as num).toDouble(),
      );
    } catch (_) {
      if (mounted) _message('Voice is not available on this phone.');
    }
  }

  Future<void> _testVibration() async {
    try {
      await AccessibilityService.instance.vibrate(
        _s['haptic_intensity'] as String,
      );
    } catch (_) {
      if (mounted) _message('Vibration is not available on this phone.');
    }
  }

  Future<void> _testFlash() async {
    try {
      await AccessibilityService.instance.flashScreen(context);
    } catch (_) {
      if (mounted) _message('Could not flash the screen.');
    }
  }

  Widget _testButton(
    AppColors c,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: c.primary,
        side: BorderSide(color: c.primary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Future<void> _save(String key, dynamic value) async {
    setState(() => _s[key] = value);
    _apply();
    try {
      await widget.dio.put(_url, data: {key: value});
      _saved[key] = value;
    } catch (_) {
      if (!mounted) return;
      setState(() => _s[key] = _saved[key]); // put the old value back
      _apply();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Check your connection.')),
      );
    }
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
          'Accessibility',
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
                  _sectionHeader(c, 'Visual and Typography'),
                  _visualCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'High Contrast Mode'),
                  _card(c, [
                    _switchRow(
                      c,
                      Icons.contrast,
                      'high_contrast',
                      'High contrast',
                      'Boosts text to background contrast for critical clinical readings, alerts, and vital stats.',
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Voice and Audio Triage'),
                  _voiceCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Hearing and Haptic Feedback'),
                  _hearingCard(c),
                ],
              ),
            ),
    );
  }

  // Text size slider with a  preview box.
  Widget _visualCard(AppColors c) {
    final scale = (_s['text_scale'] as num).toDouble();
    return _card(c, [
      _rowTitle(c, Icons.text_fields, 'Text size', '${(scale * 100).round()}%'),
      _slider(
        c,
        Slider(
          value: scale,
          min: 1.0,
          max: 2.0,
          divisions: 20,
          label: '${(scale * 100).round()}%',
          onChanged: (v) => setState(() => _s['text_scale'] = v),
          onChangeEnd: (v) => _save('text_scale', v),
        ),
      ),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Heart rate 78 bpm. Take 1 tablet after food.',
          textScaler: TextScaler.linear(scale),
          style: TextStyle(color: c.onSurface, fontSize: 13),
        ),
      ),
    ]);
  }

  // Two toggles and the text to speech speed.
  Widget _voiceCard(AppColors c) {
    final speed = (_s['tts_speed'] as num).toDouble();
    final index = _ttsSpeeds
        .indexOf(speed)
        .clamp(0, _ttsSpeeds.length - 1)
        .toInt();
    return _card(c, [
      _switchRow(
        c,
        Icons.record_voice_over_outlined,
        'voice_guidance',
        'Voice guided interaction',
        'Reads out prescriptions and lets you log daily symptoms hands free.',
      ),
      _switchRow(
        c,
        Icons.volume_up_outlined,
        'audio_readout',
        'Audio readout',
        'Reads screen content aloud.',
      ),
      _rowTitle(
        c,
        Icons.speed,
        'Text to speech speed',
        '${_ttsSpeeds[index]}x',
      ),
      _slider(
        c,
        Slider(
          value: index.toDouble(),
          min: 0,
          max: (_ttsSpeeds.length - 1).toDouble(),
          divisions: _ttsSpeeds.length - 1,
          label: '${_ttsSpeeds[index]}x',
          onChanged: (v) =>
              setState(() => _s['tts_speed'] = _ttsSpeeds[v.round()]),
          onChangeEnd: (v) => _save('tts_speed', _ttsSpeeds[v.round()]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _testButton(c, Icons.play_arrow, 'Test voice', _testVoice),
      ),
    ]);
  }

  // Screen flash toggle and vibration strength.
  Widget _hearingCard(AppColors c) {
    return _card(c, [
      _switchRow(
        c,
        Icons.flash_on_outlined,
        'screen_flash_alerts',
        'Screen flash on emergency alerts',
        'Flashes the phone screen and LED during urgent medication or vital alerts, for hearing impaired users.',
      ),
      _rowTitle(c, Icons.vibration, 'Vibration strength', ''),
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
            ButtonSegment(value: 'low', label: Text('Low')),
            ButtonSegment(value: 'medium', label: Text('Medium')),
            ButtonSegment(value: 'strong', label: Text('Strong')),
            ButtonSegment(value: 'continuous', label: Text('Continuous')),
          ],
          selected: {_s['haptic_intensity'] as String},
          onSelectionChanged: (v) => _save('haptic_intensity', v.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _testButton(c, Icons.vibration, 'Test vibration', _testVibration),
            _testButton(c, Icons.flash_on, 'Test screen flash', _testFlash),
          ],
        ),
      ),
    ]);
  }

  // ---------- shared pieces, styled like account_setting_screen.dart ----------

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

  // Icon, title and a value on the right (used above sliders).
  Widget _rowTitle(AppColors c, IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          _iconTile(c, icon),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: c.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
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
          Expanded(
            child: Column(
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
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                ),
              ],
            ),
          ),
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
