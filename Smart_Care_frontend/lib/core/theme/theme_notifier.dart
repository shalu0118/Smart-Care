import 'package:flutter/material.dart';

import '../../services/api_service.dart';

class ThemeNotifier extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  void toggleTheme() {
    _themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
  }

  // Accessibility settings used across the whole app.
  double _textScale = 1.0;
  bool _highContrast = false;
  bool _voiceGuidance = false;
  bool _audioReadout = false;
  double _ttsSpeed = 1.0;
  bool _screenFlashAlerts = false;
  String _hapticIntensity = 'medium';

  double get textScale => _textScale;
  bool get highContrast => _highContrast;
  bool get voiceGuidance => _voiceGuidance;
  bool get audioReadout => _audioReadout;
  double get ttsSpeed => _ttsSpeed;
  bool get screenFlashAlerts => _screenFlashAlerts;
  String get hapticIntensity => _hapticIntensity;

  void setAccessibility({
    double? textScale,
    bool? highContrast,
    bool? voiceGuidance,
    bool? audioReadout,
    double? ttsSpeed,
    bool? screenFlashAlerts,
    String? hapticIntensity,
  }) {
    _textScale = textScale ?? _textScale;
    _highContrast = highContrast ?? _highContrast;
    _voiceGuidance = voiceGuidance ?? _voiceGuidance;
    _audioReadout = audioReadout ?? _audioReadout;
    _ttsSpeed = ttsSpeed ?? _ttsSpeed;
    _screenFlashAlerts = screenFlashAlerts ?? _screenFlashAlerts;
    _hapticIntensity = hapticIntensity ?? _hapticIntensity;
    notifyListeners();
  }

  /// Loads the saved accessibility settings from the backend.
  /// Call it once after login. If it fails, the current values stay.
  Future<void> loadAccessibility() async {
    try {
      final res = await ApiService().dio.get('/api/settings/accessibility');
      final s = res.data['settings'];
      setAccessibility(
        textScale: (s['text_scale'] as num).toDouble(),
        highContrast: s['high_contrast'] as bool,
        voiceGuidance: s['voice_guidance'] as bool,
        audioReadout: s['audio_readout'] as bool,
        ttsSpeed: (s['tts_speed'] as num).toDouble(),
        screenFlashAlerts: s['screen_flash_alerts'] as bool,
        hapticIntensity: s['haptic_intensity'] as String,
      );
    } catch (_) {}
  }
}
