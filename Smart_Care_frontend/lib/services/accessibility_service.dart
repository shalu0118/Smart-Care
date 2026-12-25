import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:vibration/vibration.dart';

import '../core/theme/theme_notifier.dart';

/// Voice, vibration and screen flash for the Accessibility settings.
///
/// The low level methods (speak, vibrate, flashScreen) always work, so the
/// Test buttons can use them. For real features use the two methods that obey
/// the user's settings:
///   - readAloud(a, text) for "Audio readout"
///   - emergencyAlert(context, a) for urgent medication or vital alerts
/// where `a` is context.read<ThemeNotifier>().
class AccessibilityService {
  AccessibilityService._();
  static final AccessibilityService instance = AccessibilityService._();

  final FlutterTts _tts = FlutterTts();

  // ---------- voice ----------

  /// speedMultiplier is 0.5, 1.0, 1.5 or 2.0 (the plugin's own scale is
  /// half of that: 0.5 is normal speed).
  Future<void> speak(String text, double speedMultiplier) async {
    await _tts.awaitSpeakCompletion(
      true,
    ); // this method ends when the voice ends
    await _tts.stop();
    await _tts.setSpeechRate(speedMultiplier / 2);
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() => _tts.stop();

  /// Reads text aloud only if the user turned on Audio readout.
  Future<void> readAloud(ThemeNotifier a, String text) async {
    if (!a.audioReadout) return;
    await speak(text, a.ttsSpeed);
  }

  // ---------- vibration ----------

  /// intensity is low, medium, strong or continuous. Set repeat to keep a
  /// continuous vibration going until cancelVibration() is called.
  Future<void> vibrate(String intensity, {bool repeat = false}) async {
    final hasVibrator = await Vibration.hasVibrator();
    if (hasVibrator != true) return;

    switch (intensity) {
      case 'low':
        await Vibration.vibrate(duration: 200, amplitude: 60);
      case 'strong':
        await Vibration.vibrate(duration: 800, amplitude: 255);
      case 'continuous':
        await Vibration.vibrate(
          pattern: [0, 1000, 300, 1000, 300, 1000],
          intensities: [0, 255, 0, 255, 0, 255],
          repeat: repeat ? 0 : -1,
        );
      default: // medium
        await Vibration.vibrate(duration: 400, amplitude: 150);
    }
  }

  Future<void> cancelVibration() => Vibration.cancel();

  // ---------- screen flash ----------

  /// Flashes the whole screen white. Two flashes a second, which is under the
  /// three a second limit for people who are sensitive to flashing lights.
  Future<void> flashScreen(BuildContext context, {int times = 3}) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final isOn = ValueNotifier<bool>(false);
    final entry = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: ValueListenableBuilder<bool>(
          valueListenable: isOn,
          builder: (context, on, child) => ColoredBox(
            color: on ? Colors.white : Colors.transparent,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      for (var i = 0; i < times; i++) {
        isOn.value = true;
        await Future.delayed(const Duration(milliseconds: 250));
        isOn.value = false;
        await Future.delayed(const Duration(milliseconds: 250));
      }
    } finally {
      entry.remove();
      isOn.dispose();
    }
  }

  // ---------- real alerts ----------

  /// Call this when an urgent medication or vital alert fires. It flashes the
  /// screen if the user turned that on, and always vibrates at the strength
  /// the user chose.
  Future<void> emergencyAlert(BuildContext context, ThemeNotifier a) async {
    if (a.screenFlashAlerts) {
      flashScreen(context); // runs alongside the vibration
    }
    await vibrate(a.hapticIntensity);
  }
}
