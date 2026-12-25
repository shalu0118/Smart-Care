import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

class BookConsultantScreen extends StatefulWidget {
  /// Optional: opens with this specialty selected (used by the symptom checker).
  final String? initialSpecialty;

  /// Optional: fills the "reason" box (used by the symptom checker).
  final String? reason;

  const BookConsultantScreen({super.key, this.initialSpecialty, this.reason});

  @override
  State<BookConsultantScreen> createState() => _BookConsultantScreenState();
}

class _BookConsultantScreenState extends State<BookConsultantScreen> {
  final _api = ApiService();

  final List<String> _specialties = [
    "All",
    "General Physician",
    "Dermatologist",
    "Pulmonologist",
    "Gastroenterologist",
    "Cardiologist",
  ];

  String _specialty = "All";
  List<Map<String, dynamic>> _doctors = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialSpecialty != null &&
        _specialties.contains(widget.initialSpecialty)) {
      _specialty = widget.initialSpecialty!;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _api.getDoctors(
        specialty: _specialty == "All" ? null : _specialty,
      );
      final list = (r.data["doctors"] as List)
          .map((d) => Map<String, dynamic>.from(d))
          .toList();
      setState(() => _doctors = list);
    } catch (_) {
      setState(
        () => _error = "Could not load doctors. Is the backend running?",
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBooking(Map<String, dynamic> doctor) async {
    final c = AppColors.of(context);
    final booked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _BookingSheet(doctor: doctor, reason: widget.reason),
    );
    if (booked != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Booked with ${doctor["name"]} on ${booked["appointment_date"]} at ${booked["slot_time"]}",
          ),
        ),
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
        title: Text(
          "Book Consultant",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _specialties.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = _specialties[i];
                  final selected = s == _specialty;
                  return ChoiceChip(
                    label: Text(s, style: const TextStyle(fontSize: 11)),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _specialty = s);
                      _load();
                    },
                  );
                },
              ),
            ),
            Expanded(child: _body(c)),
          ],
        ),
      ),
    );
  }

  Widget _body(AppColors c) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.redAccent, fontSize: 12),
          ),
        ),
      );
    }
    if (_doctors.isEmpty) {
      return Center(
        child: Text(
          "No doctors found for this specialty.",
          style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _doctors.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _doctorCard(c, _doctors[i]),
    );
  }

  Widget _doctorCard(AppColors c, Map<String, dynamic> d) {
    final place = [
      d["hospital"],
      d["city"],
    ].where((e) => e != null && e.toString().isNotEmpty).join(", ");

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.person_outline, color: c.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d["name"] ?? "",
                      style: TextStyle(
                        color: c.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      d["specialty"] ?? "",
                      style: TextStyle(color: c.primary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (place.isNotEmpty)
            Text(
              place,
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            ),
          const SizedBox(height: 2),
          Text(
            [
              if (d["experience_years"] != null)
                "${d["experience_years"]} years experience",
              if (d["languages"] != null) "${d["languages"]}",
            ].join("  |  "),
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                d["fee"] != null ? "Fee: Rs. ${d["fee"]}" : "",
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              ElevatedButton(
                onPressed: () => _openBooking(d),
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                ),
                child: const Text(
                  "Book",
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BookingSheet extends StatefulWidget {
  final Map<String, dynamic> doctor;
  final String? reason;

  const _BookingSheet({required this.doctor, this.reason});

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  final _api = ApiService();
  late final TextEditingController _reasonController;

  DateTime _date = DateTime.now();
  List<String> _slots = [];
  String? _slot;
  bool _loadingSlots = true;
  bool _booking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController(text: widget.reason ?? "");
    _loadSlots();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String get _dateText =>
      "${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}";

  Future<void> _loadSlots() async {
    setState(() {
      _loadingSlots = true;
      _slot = null;
      _error = null;
    });
    try {
      final r = await _api.getDoctorSlots(widget.doctor["id"], _dateText);
      setState(() => _slots = List<String>.from(r.data["slots"]));
    } catch (_) {
      setState(() => _error = "Could not load time slots.");
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (picked != null) {
      setState(() => _date = picked);
      _loadSlots();
    }
  }

  Future<void> _book() async {
    if (_slot == null) return;
    setState(() {
      _booking = true;
      _error = null;
    });
    try {
      final r = await _api.bookAppointment(
        doctorId: widget.doctor["id"],
        date: _dateText,
        slotTime: _slot!,
        reason: _reasonController.text.trim(),
      );
      if (mounted) {
        Navigator.pop(
          context,
          Map<String, dynamic>.from(r.data["appointment"]),
        );
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      setState(
        () => _error = data is Map && data["message"] != null
            ? data["message"].toString()
            : "Could not book. Try again.",
      );
    } catch (_) {
      setState(() => _error = "Could not book. Try again.");
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.doctor["name"] ?? "",
              style: TextStyle(
                color: c.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              widget.doctor["specialty"] ?? "",
              style: TextStyle(color: c.primary, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Text(
              "DATE",
              style: TextStyle(
                color: c.onSurfaceVariant,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(_dateText),
              style: OutlinedButton.styleFrom(
                foregroundColor: c.onSurface,
                side: BorderSide(color: c.cardBorder),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              "TIME",
              style: TextStyle(
                color: c.onSurfaceVariant,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            if (_loadingSlots)
              const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_slots.isEmpty)
              Text(
                "No free slots on this date. Pick another date.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _slots.map((s) {
                  return ChoiceChip(
                    label: Text(s, style: const TextStyle(fontSize: 12)),
                    selected: _slot == s,
                    onSelected: (_) => setState(() => _slot = s),
                  );
                }).toList(),
              ),
            const SizedBox(height: 14),
            Text(
              "REASON (OPTIONAL)",
              style: TextStyle(
                color: c.onSurfaceVariant,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reasonController,
              maxLines: 2,
              style: TextStyle(color: c.onSurface, fontSize: 13),
              decoration: InputDecoration(
                hintText: "e.g. fever for 2 days",
                hintStyle: TextStyle(
                  color: c.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.cardBorder),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (_slot == null || _booking) ? null : _book,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _booking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        "Confirm Booking",
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
