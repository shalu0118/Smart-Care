import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../services/accessibility_service.dart';
import '../services/reminder_alarms.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/theme_notifier.dart';

class PrescriptionScanScreen extends StatefulWidget {
  const PrescriptionScanScreen({super.key});

  @override
  State<PrescriptionScanScreen> createState() => _PrescriptionScanScreenState();
}

class _PrescriptionScanScreenState extends State<PrescriptionScanScreen> {
  File? _selectedImage;
  bool _isLoading = false;
  List<dynamic>? _results;
  String? _error;

  // Safety check results by lowercase medicine name.
  Map<String, dynamic> _safety = {};
  bool _safetyLoading = false;
  bool _safetyFailed = false;

  // Why each medicine is used, by lowercase medicine name.
  Map<String, dynamic> _info = {};
  bool _infoLoading = false;

  // Medicines already added to Reminders, and ones being added right now.
  final Set<dynamic> _added = {};
  final Set<dynamic> _addingIds = {};

  // Default time for each dose. They can be changed later on the Reminders page.
  static const Map<String, String> _defaultDoseTimes = {
    "morning": "08:00",
    "afternoon": "14:00",
    "night": "21:00",
  };

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source);

    if (pickedFile != null) {
      setState(() {
        _selectedImage = File(pickedFile.path);
        _results = null;
        _error = null;
        _safety = {};
        _safetyFailed = false;
        _info = {};
      });
    }
  }

  Future<void> _scanPrescription() async {
    if (_selectedImage == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await ApiService().scanPrescription(
        _selectedImage!.path,
      );
      setState(() {
        _results = response.data["saved_prescriptions"];
        _isLoading = false;
        _safety = {};
        _safetyFailed = false;
        _info = {};
      });
      // Check the detected medicines against the user's health profile, and
      // look up why each one is used.
      if (_results?.isNotEmpty ?? false) {
        await Future.wait([_runSafetyCheck(), _loadMedicineInfo()]);
      }
      // Read the result aloud if the user turned on voice guidance or audio readout.
      if (mounted && (_results?.isNotEmpty ?? false)) {
        final a = context.read<ThemeNotifier>();
        if (a.audioReadout || a.voiceGuidance) _readAloud();
      }
    } catch (e) {
      setState(() {
        _error = "Scan failed: $e";
        _isLoading = false;
      });
    }
  }

  // ---------- drug safety ----------

  Future<void> _runSafetyCheck() async {
    final names = <String>[];
    for (final item in _results ?? []) {
      final n = (item["medicine_name"] ?? "").toString().trim();
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    if (names.isEmpty) return;

    setState(() {
      _safetyLoading = true;
      _safetyFailed = false;
    });
    try {
      final res = await ApiService().dio.post(
        '/api/prescription/safety-check',
        data: {"medicine_names": names},
      );
      final map = <String, dynamic>{};
      for (final r in res.data["safety_results"]) {
        map[r["medicine_name"].toString().toLowerCase()] = r;
      }
      if (!mounted) return;
      setState(() {
        _safety = map;
        _safetyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _safetyLoading = false;
        _safetyFailed = true;
      });
    }
  }

  dynamic _safetyFor(dynamic item) =>
      _safety[(item["medicine_name"] ?? "").toString().toLowerCase()];

  String _spokenSafety(dynamic item) {
    final r = _safetyFor(item);
    if (r == null) return "";
    switch (r["status"]) {
      case "warning":
        final flags = (r["flags"] as List).join(". ");
        return "Safety warning. $flags. ";
      case "safe":
        return "No conflicts found with your health profile. ";
      case "not_found":
        return "No FDA label found for this medicine. ";
      default:
        return "";
    }
  }

  // ---------- why it is used, and how often ----------

  Future<void> _loadMedicineInfo() async {
    final names = <String>[];
    for (final item in _results ?? []) {
      final n = (item["medicine_name"] ?? "").toString().trim();
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    if (names.isEmpty) return;

    setState(() => _infoLoading = true);
    try {
      // The purpose is shown in the app language chosen in settings.
      var language = "en";
      try {
        final s = await ApiService().dio.get('/api/settings/language');
        final l = s.data['settings']['interface_language'];
        if (l is String) language = l;
      } catch (_) {}

      final res = await ApiService().dio.post(
        '/api/prescription/medicine-info',
        data: {"medicine_names": names, "language": language},
      );
      final map = <String, dynamic>{};
      for (final r in res.data["medicine_info"]) {
        map[r["medicine_name"].toString().trim().toLowerCase()] = r;
      }
      if (!mounted) return;
      setState(() {
        _info = map;
        _infoLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _infoLoading = false);
    }
  }

  dynamic _infoFor(dynamic item) =>
      _info[(item["medicine_name"] ?? "").toString().trim().toLowerCase()];

  // What the medicine is used for, or null if it is not in the list.
  String? _purposeFor(dynamic item) {
    final r = _infoFor(item);
    if (r == null || r["found"] != true) return null;
    final p = (r["purpose"] ?? "").toString().trim();
    return p.isEmpty ? null : p;
  }

  // "2 times a day: morning, night" from the scanned doses, or null if unknown.
  String? _timesPerDay(dynamic item) {
    final parts = <String>[];
    for (final slot in ["morning", "afternoon", "night"]) {
      final n = item[slot] ?? 0;
      if (n == 0) continue;
      parts.add(n is num && n > 1 ? "$slot ($n tablets)" : slot);
    }
    if (parts.isEmpty) return null;
    final times = parts.length;
    return "$times ${times == 1 ? "time" : "times"} a day: ${parts.join(", ")}";
  }

  // ---------- reminders ----------

  // Creates a daily tablet reminder from the scanned morning, afternoon and
  // night doses. /api/reminders accepts several doses for one medicine.
  Future<void> _addToReminders(dynamic item) async {
    final id = item["id"];
    if (_added.contains(id) || _addingIds.contains(id)) return;

    final doses = <Map<String, String>>[];
    final counts = <String>[];
    for (final slot in ["morning", "afternoon", "night"]) {
      final n = item[slot] ?? 0;
      if (n != 0) {
        doses.add({"slot": slot, "dose_time": _defaultDoseTimes[slot]!});
        if (n is num && n > 1) {
          counts.add("${slot[0].toUpperCase()}${slot.substring(1)} $n tablets");
        }
      }
    }
    if (doses.isEmpty) return;

    final noteParts = <String>[];
    final timing = item["timing"];
    if (timing != null) noteParts.add(timing.toString());
    if (counts.isNotEmpty) noteParts.add(counts.join(", "));

    setState(() => _addingIds.add(id));
    try {
      await ApiService().dio.post(
        '/api/reminders',
        data: {
          "medicine_name": item["medicine_name"],
          "kind": "tablet",
          "dose_date": null,
          "note": noteParts.join(". "),
          "doses": doses,
        },
      );
      // Phone alerts are set up from the full reminder list.
      final res = await ApiService().dio.get('/api/reminders');
      final list = (res.data['reminders'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      ReminderAlarms.instance.sync(list);
      if (!mounted) return;
      setState(() {
        _addingIds.remove(id);
        _added.add(id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Added to reminders. You can change the times on the Reminders page.",
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _addingIds.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not add the reminder. Check your connection."),
        ),
      );
    }
  }

  // ---------- read aloud ----------

  String _spokenMedicine(dynamic item) {
    final name = item["medicine_name"] ?? "Unknown medicine";
    final slots = <String>[];
    if ((item["morning"] ?? 0) != 0) slots.add("morning ${item["morning"]}");
    if ((item["afternoon"] ?? 0) != 0) {
      slots.add("afternoon ${item["afternoon"]}");
    }
    if ((item["night"] ?? 0) != 0) slots.add("night ${item["night"]}");

    final purpose = _purposeFor(item);
    final used = purpose != null ? "Used for $purpose " : "";

    String dose;
    if (slots.isNotEmpty) {
      dose = "take it ${_timesPerDay(item)}";
    } else if (item["dosage"] != null) {
      dose = "dosage ${item["dosage"]}";
    } else {
      return "$name. ${used}Dosage unclear, needs manual review. ${_spokenSafety(item)}";
    }
    final timing = item["timing"];
    return "$name. $used$dose${timing != null ? ", $timing" : ""}. ${_spokenSafety(item)}";
  }

  Future<void> _readAloud() async {
    final results = _results;
    if (results == null || results.isEmpty) return;
    final count = results.length;
    final text = StringBuffer(
      "$count medicine${count == 1 ? "" : "s"} detected. ",
    );
    for (final item in results) {
      text.write(_spokenMedicine(item));
    }
    try {
      await AccessibilityService.instance.speak(
        text.toString(),
        context.read<ThemeNotifier>().ttsSpeed,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    AccessibilityService.instance.stopSpeaking();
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "SMARTCARE ",
              style: TextStyle(
                color: c.secondary,
                fontSize: 10,
                letterSpacing: 1,
              ),
            ),
            Text(
              "Scan Prescription",
              style: TextStyle(
                color: c.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Info banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  border: Border.all(color: c.cardBorder),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, color: c.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "AI-Powered Medical OCR — extracts medicines, dosage and timing from your prescription photo.",
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Image preview viewport
              Container(
                height: 220,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.cardBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: _selectedImage != null
                    ? Image.file(_selectedImage!, fit: BoxFit.cover)
                    : Center(
                        child: Text(
                          "No image selected",
                          style: TextStyle(
                            color: c.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 16),

              // Camera / Gallery source cards
              Row(
                children: [
                  Expanded(
                    child: _sourceCard(
                      c,
                      icon: Icons.camera_alt_outlined,
                      label: "Camera",
                      sublabel: "Take photo in light",
                      color: c.primary,
                      onTap: () => _pickImage(ImageSource.camera),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _sourceCard(
                      c,
                      icon: Icons.photo_library_outlined,
                      label: "Gallery",
                      sublabel: _selectedImage != null
                          ? "Document selected"
                          : "Choose a file",
                      color: c.secondary,
                      selected: _selectedImage != null,
                      onTap: () => _pickImage(ImageSource.gallery),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Scan button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _selectedImage == null || _isLoading
                      ? null
                      : _scanPrescription,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          "Scan & Parse Prescription",
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                ),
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

              if (_results != null && _results!.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    "No medicines with clear dosage detected. Try a clearer photo.",
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ),

              if (_results != null && _results!.isNotEmpty) ...[
                Row(
                  children: [
                    Icon(Icons.circle, color: c.primary, size: 8),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Parsed Results • ${_results!.length} Medicine${_results!.length == 1 ? '' : 's'} Detected",
                        style: TextStyle(
                          color: c.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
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
                        size: 22,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ..._results!.map((item) => _medicineCard(c, item)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceCard(
    AppColors c, {
    required IconData icon,
    required String label,
    required String sublabel,
    required Color color,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.5) : c.cardBorder,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: c.onSurface,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: TextStyle(
                color: color.withValues(alpha: 0.85),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _safetySection(AppColors c, dynamic item) {
    if (_safetyLoading) {
      return Row(
        children: [
          const SizedBox(
            height: 12,
            width: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(
            "Checking safety...",
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
        ],
      );
    }
    if (_safetyFailed) {
      return Row(
        children: [
          Expanded(
            child: Text(
              "Safety check could not be completed.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            ),
          ),
          TextButton(
            onPressed: _runSafetyCheck,
            child: const Text("Retry", style: TextStyle(fontSize: 11)),
          ),
        ],
      );
    }
    final r = _safetyFor(item);
    if (r == null) return const SizedBox.shrink();

    final status = r["status"];
    final flags = (r["flags"] as List?) ?? [];
    Color color;
    IconData icon;
    String title;
    switch (status) {
      case "warning":
        color = Colors.orange;
        icon = Icons.warning_amber_rounded;
        title = "Safety warning (${flags.length})";
      case "safe":
        color = Colors.green;
        icon = Icons.check_circle_outline;
        title = "No conflicts found with your profile";
      case "not_found":
        color = c.onSurfaceVariant;
        icon = Icons.help_outline;
        title = "No FDA label found for this name";
      default:
        color = c.onSurfaceVariant;
        icon = Icons.help_outline;
        title = "Safety unknown";
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          for (final f in flags)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 22),
              child: Text(
                f.toString(),
                style: TextStyle(color: c.onSurface, fontSize: 11),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 22),
            child: Text(
              status == "not_found"
                  ? "Try the generic name. Ask your pharmacist to confirm."
                  : "Based on the FDA label and your saved profile. Confirm with your doctor or pharmacist.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _medicineCard(AppColors c, dynamic item) {
    final morning = item["morning"] ?? 0;
    final afternoon = item["afternoon"] ?? 0;
    final night = item["night"] ?? 0;
    final timing = item["timing"];
    final name = item["medicine_name"] ?? "Unknown";
    final hasDosage =
        item["dosage"] != null || morning != 0 || afternoon != 0 || night != 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: TextStyle(
              color: c.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          _infoSection(c, item),
          if (hasDosage)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      "$morning - $afternoon - $night",
                      style: TextStyle(
                        color: c.primary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    timing ?? "Timing not specified",
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                "Dosage unclear — needs manual review",
                style: TextStyle(color: Colors.orange, fontSize: 11),
              ),
            ),
          if (morning != 0 || afternoon != 0 || night != 0) ...[
            const SizedBox(height: 8),
            _reminderButton(c, item),
          ],
          const SizedBox(height: 8),
          _safetySection(c, item),
        ],
      ),
    );
  }

  // "USED FOR" and "HOW OFTEN" shown above the dose box.
  Widget _infoSection(AppColors c, dynamic item) {
    final purpose = _purposeFor(item);
    final times = _timesPerDay(item);
    final rows = <Widget>[];

    if (_infoLoading) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const SizedBox(
                height: 12,
                width: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(
                "Looking up what it is used for...",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    } else if (purpose != null) {
      rows.add(_infoRow(c, "USED FOR", purpose));
      if (_infoFor(item)["approximate"] == true) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "Closest match to the scanned name. Confirm with your pharmacist.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
            ),
          ),
        );
      }
    } else if (_infoFor(item) != null) {
      rows.add(
        _infoRow(
          c,
          "USED FOR",
          "Not in our medicine list. Ask your pharmacist what it is for.",
        ),
      );
    }

    if (times != null) rows.add(_infoRow(c, "HOW OFTEN", times));

    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget _infoRow(AppColors c, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: c.onSurfaceVariant,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: c.onSurface, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _reminderButton(AppColors c, dynamic item) {
    final id = item["id"];
    final added = _added.contains(id);
    final busy = _addingIds.contains(id);

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: added || busy ? null : () => _addToReminders(item),
        style: OutlinedButton.styleFrom(
          foregroundColor: c.primary,
          side: BorderSide(color: c.primary.withValues(alpha: 0.4)),
          padding: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                added ? Icons.check_circle_outline : Icons.alarm_add_outlined,
                size: 16,
              ),
        label: Text(
          added ? "Added to reminders" : "Add to Reminders",
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
