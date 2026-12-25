import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../core/theme/app_colors.dart';
import '../core/theme/theme_notifier.dart';
import '../services/accessibility_service.dart';
import '../services/api_service.dart';
import '../widgets/emergency_card.dart';
import 'book_consultant_screen.dart';

class SymptomCheckScreen extends StatefulWidget {
  const SymptomCheckScreen({super.key});

  @override
  State<SymptomCheckScreen> createState() => _SymptomCheckScreenState();
}

class _SymptomCheckScreenState extends State<SymptomCheckScreen> {
  final _symptomController = TextEditingController();
  final _api = ApiService();
  bool _isLoading = false;
  String? _result;
  bool _emergency = false;
  String? _error;

  final List<String> _quickTags = [
    "Fever",
    "Dry Cough",
    "Headache",
    "Sore Throat",
    "Chills",
    "Fatigue",
  ];

  // ---------- voice input ----------
  // The phone's recognizer stops after about 2 seconds of quiet, so this keeps
  // starting it again until the user has been silent for _silenceToFinish.
  // Then it stops and evaluates the symptoms by itself.

  static const _silenceToFinish = Duration(seconds: 3); // quiet after speaking
  static const _noSpeechTimeout = Duration(seconds: 10); // nothing said at all

  final _speech = stt.SpeechToText();
  bool _speechReady = false;
  bool _listening = false; // mic icon state
  bool _voiceActive = false; // a voice session is running
  bool _restarting = false;
  bool _heardSpeech = false;
  DateTime _lastHeard = DateTime.now();
  Timer? _voiceTimer;
  String _spokenBase = ''; // what was typed before the mic was tapped
  String _latestSpoken = ''; // everything heard in this session so far
  String _committed = ''; // heard before the current recognizer run started

  @override
  void initState() {
    super.initState();
    // With Voice guided interaction on, ask the question and start listening.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<ThemeNotifier>().voiceGuidance) {
        _guidedStart();
      }
    });
  }

  Future<void> _guidedStart() async {
    try {
      await AccessibilityService.instance.speak(
        "What symptoms are you experiencing today?",
        context.read<ThemeNotifier>().ttsSpeed,
      );
    } catch (_) {}
    if (mounted && !_voiceActive) _startVoice();
  }

  Future<bool> _initSpeech() async {
    if (_speechReady) return true;
    try {
      _speechReady = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') _runEnded();
        },
        onError: (error) {
          if (error.permanent) {
            _finishVoice(evaluate: false);
          } else {
            _runEnded();
          }
        },
      );
    } catch (_) {
      _speechReady = false;
    }
    return _speechReady;
  }

  Future<void> _toggleListening() async {
    if (_voiceActive) {
      await _finishVoice(evaluate: _heardSpeech);
    } else {
      await _startVoice();
    }
  }

  Future<void> _startVoice() async {
    if (!await _initSpeech()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Voice input is not available. Check the microphone permission.",
            ),
          ),
        );
      }
      return;
    }
    await AccessibilityService.instance.stopSpeaking();
    if (!mounted) return;
    _spokenBase = _symptomController.text.trim();
    _latestSpoken = '';
    _committed = '';
    _heardSpeech = false;
    _lastHeard = DateTime.now();
    _voiceActive = true;
    setState(() => _listening = true);
    _voiceTimer?.cancel();
    _voiceTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _checkSilence(),
    );
    _listenRun();
  }

  // Starts one recognizer run. It is started again whenever a run ends.
  Future<void> _listenRun() async {
    if (!_voiceActive || !mounted) return;
    if (_speech.isListening) {
      Future.delayed(const Duration(milliseconds: 300), _listenRun);
      return;
    }
    _committed = _latestSpoken;
    try {
      await _speech.listen(
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isEmpty) return;
          _heardSpeech = true;
          _lastHeard = DateTime.now();
          final spoken = _committed.isEmpty ? words : "$_committed $words";
          _latestSpoken = spoken;
          _symptomController.text = _spokenBase.isEmpty
              ? spoken
              : "$_spokenBase, $spoken";
          _symptomController.selection = TextSelection.fromPosition(
            TextPosition(offset: _symptomController.text.length),
          );
        },
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 6),
      );
    } catch (_) {
      _finishVoice(evaluate: false);
    }
  }

  void _runEnded() {
    if (!mounted) return;
    if (!_voiceActive) {
      setState(() => _listening = false);
      return;
    }
    if (_restarting) return;
    _restarting = true;
    Future.delayed(const Duration(milliseconds: 250), () {
      _restarting = false;
      _listenRun();
    });
  }

  void _checkSilence() {
    if (!_voiceActive) return;
    final quiet = DateTime.now().difference(_lastHeard);
    if (_heardSpeech && quiet >= _silenceToFinish) {
      _finishVoice(evaluate: true);
    } else if (!_heardSpeech && quiet >= _noSpeechTimeout) {
      _finishVoice(evaluate: false);
    }
  }

  // Ends the voice session. With evaluate the symptoms are checked right away,
  // so the user does not have to press Evaluate.
  Future<void> _finishVoice({required bool evaluate}) async {
    if (!_voiceActive) return;
    _voiceActive = false;
    _voiceTimer?.cancel();
    try {
      await _speech.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _listening = false);
    if (evaluate && _symptomController.text.trim().isNotEmpty && !_isLoading) {
      _checkSymptom();
    }
  }

  void _addTag(String tag) {
    final current = _symptomController.text;
    _symptomController.text = current.isEmpty ? tag : "$current, $tag";
    _symptomController.selection = TextSelection.fromPosition(
      TextPosition(offset: _symptomController.text.length),
    );
  }

  void _comingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$feature — coming in a later module")),
    );
  }

  Future<void> _checkSymptom() async {
    if (_symptomController.text.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _result = null;
      _emergency = false;
    });

    try {
      final response = await _api.checkSymptom(_symptomController.text.trim());
      final data = response.data;

      if (data["status"] == "success") {
        setState(() {
          _result = data["predicted_disease"];
          _emergency = data["emergency"] == true;
        });
        // Read the result aloud if the user turned on audio readout or voice guidance.
        if (mounted) {
          final a = context.read<ThemeNotifier>();
          if (a.audioReadout || a.voiceGuidance) _readAloud();
        }
      } else {
        setState(() => _error = data["message"] ?? "Something went wrong.");
      }
    } catch (e) {
      setState(
        () => _error = "Could not reach the server. Is the backend running?",
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _readAloud() async {
    if (_result == null) return;
    try {
      await AccessibilityService.instance.speak(
        "POSSIBLE CONDITION: $_result. This is an AI-based educational estimate, not a diagnosis. Seek immediate care if symptoms are severe.",
        context.read<ThemeNotifier>().ttsSpeed,
      );
    } catch (_) {}
  }

  // Picks a doctor type from the predicted condition.
  String _specialtyFor(String disease) {
    final d = disease.toLowerCase();
    const skin = ["psoriasis", "impetigo", "fungal", "acne", "chicken"];
    const lungs = ["pneumonia", "asthma"];
    const stomach = ["jaundice", "gastro", "ulcer", "hemorrhoid"];
    const heart = ["hypertension"];
    if (skin.any(d.contains)) return "Dermatologist";
    if (lungs.any(d.contains)) return "Pulmonologist";
    if (stomach.any(d.contains)) return "Gastroenterologist";
    if (heart.any(d.contains)) return "Cardiologist";
    return "General Physician";
  }

  void _openBooking() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookConsultantScreen(
          initialSpecialty: _specialtyFor(_result ?? ""),
          reason: _symptomController.text.trim(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    AccessibilityService.instance.stopSpeaking();
    _voiceActive = false;
    _voiceTimer?.cancel();
    _speech.cancel();
    _symptomController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          "Symptom Checker",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Describe conditions or select quick tags",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
              const SizedBox(height: 14),

              // Assistant greeting bubble
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.primary.withValues(alpha: 0.2)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        color: c.primary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "SmartCare Assistant",
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "What symptoms are you experiencing today?",
                              style: TextStyle(
                                color: c.onSurface,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "e.g. persistent fever for 2 days, dry cough, fatigue",
                              style: TextStyle(
                                color: c.onSurfaceVariant,
                                fontSize: 10,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Input box
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.cardBorder),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _symptomController,
                      maxLines: 3,
                      style: TextStyle(color: c.onSurface, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: _listening
                            ? "Listening..."
                            : "Type symptoms or touch microphone...",
                        hintStyle: TextStyle(
                          color: c.onSurfaceVariant.withValues(alpha: 0.6),
                          fontSize: 12,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                    Divider(color: c.cardBorder, height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Semantics(
                              button: true,
                              label: _listening
                                  ? "Stop voice input"
                                  : "Start voice input",
                              child: _iconCircle(
                                c,
                                icon: _listening ? Icons.mic : Icons.mic_none,
                                color: _listening
                                    ? Colors.redAccent
                                    : c.primary,
                                onTap: () => _toggleListening(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _iconCircle(
                              c,
                              icon: Icons.attach_file,
                              color: c.onSurfaceVariant,
                              onTap: () => _comingSoon("Report upload"),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: _isLoading ? null : _checkSymptom,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward, size: 16),
                          label: const Text(
                            "Evaluate",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Quick tags
              Text(
                "COMMON QUICK TAGS",
                style: TextStyle(
                  color: c.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickTags.map((tag) {
                  return GestureDetector(
                    onTap: () => _addTag(tag),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: c.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        "+ $tag",
                        style: TextStyle(
                          color: c.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ),

              // Emergency card: shown above the result when severe symptoms are found
              if (_result != null && _emergency) ...[
                EmergencyCard(dio: _api.dio),
                const SizedBox(height: 12),
              ],

              // Prediction result card
              if (_result != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surfaceContainer,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              "POSSIBLE CONDITION",
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: "Read aloud",
                            visualDensity: VisualDensity.compact,
                            onPressed: _readAloud,
                            icon: Icon(
                              Icons.volume_up_outlined,
                              color: c.primary,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _result!,
                        style: TextStyle(
                          color: c.onSurface,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.amber,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                "This is an AI-based educational estimate, not a diagnosis. Seek immediate care if symptoms are severe.",
                                style: TextStyle(
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.amber.shade200
                                      : Colors.brown.shade800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _openBooking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(
                      Icons.video_camera_front_outlined,
                      size: 18,
                    ),
                    label: const Text(
                      "Book Doctor Consultation",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _comingSoon("Saving to health records"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.onSurface,
                      side: BorderSide(color: c.cardBorder),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      Icons.bookmark_add_outlined,
                      size: 16,
                      color: c.onSurfaceVariant,
                    ),
                    label: const Text(
                      "Save to Health Records",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconCircle(
    AppColors c, {
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          shape: BoxShape.circle,
          border: Border.all(color: c.cardBorder),
        ),
        child: Icon(icon, color: color, size: 16),
      ),
    );
  }
}
