import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';
import '../services/reminder_alarms.dart';

// ---------- shared helpers (the home screen uses these too) ----------

/// Turns a saved time such as "13:30" into "1:30 PM". Other text is shown as is.
String formatDoseTime(String? t) {
  if (t == null || t.trim().isEmpty) return "No time set";
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(t.trim());
  if (m == null) return t;
  final h = int.parse(m.group(1)!);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return "$h12:${m.group(2)} ${h >= 12 ? 'PM' : 'AM'}";
}

/// "2026-11-20", the format the backend stores dates in.
String dateKey(DateTime d) =>
    "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

const _months = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

/// "Every day", "Today", "Tomorrow" or "20 Nov 2026".
String formatDoseDate(String? d) {
  if (d == null || d.isEmpty) return "Every day";
  final now = DateTime.now();
  if (d == dateKey(now)) return "Today";
  if (d == dateKey(now.add(const Duration(days: 1)))) return "Tomorrow";
  final p = d.split("-");
  if (p.length != 3) return d;
  return "${int.parse(p[2])} ${_months[int.parse(p[1]) - 1]} ${p[0]}";
}

/// True for daily reminders and for ones dated today.
bool isDueToday(Map<String, dynamic> r) {
  final d = r["dose_date"];
  return d == null || d.toString().isEmpty || d == dateKey(DateTime.now());
}

const reminderKinds = {
  "tablet": "Tablet",
  "refill": "Refill",
  "appointment": "Doctor visit",
  "other": "Other",
};

IconData kindIcon(String? kind) {
  switch (kind) {
    case "refill":
      return Icons.local_pharmacy_outlined;
    case "appointment":
      return Icons.event_outlined;
    case "other":
      return Icons.notifications_none;
    default:
      return Icons.medication_outlined;
  }
}

const _slotOrder = ["morning", "afternoon", "night"];
const _slotNames = {
  "morning": "Morning",
  "afternoon": "Afternoon",
  "night": "Night",
};

/// "Morning, Every day, 8:00 AM". Leave out the date with withDate: false.
String reminderSubtitle(Map<String, dynamic> r, {bool withDate = true}) {
  final parts = <String>[];
  final slot = _slotNames[r["slot"]];
  if (slot != null) parts.add(slot);
  if (withDate) parts.add(formatDoseDate(r["dose_date"]));
  parts.add(formatDoseTime(r["dose_time"]));
  return parts.join(", ");
}

String doneLabel(String? kind, bool done) {
  if (kind == null || kind == "tablet") return done ? "Taken" : "Mark Taken";
  return done ? "Done" : "Mark Done";
}

// ---------- the Reminders screen ----------

/// Reminders for tablets, refills, doctor visits and anything else, each with a
/// time and a date. Uses /api/reminders. Reminders with no date repeat every
/// day. Phone alerts are set up by ReminderAlarms.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final _dio = ApiService().dio;

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  bool _waterOn = false;
  int _waterEvery = 2;

  @override
  void initState() {
    super.initState();
    _loadWater();
    _load();
  }

  Future<void> _loadWater() async {
    final w = await ReminderAlarms.instance.loadWater();
    if (!mounted) return;
    setState(() {
      _waterOn = w.on;
      _waterEvery = w.every;
    });
  }

  Future<void> _saveWater({bool? on, int? every}) async {
    setState(() {
      _waterOn = on ?? _waterOn;
      _waterEvery = every ?? _waterEvery;
    });
    await ReminderAlarms.instance.saveWater(on: _waterOn, every: _waterEvery);
    await ReminderAlarms.instance.sync(_items);
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await _dio.get('/api/reminders');
      final list = (res.data['reminders'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
        _error = null;
      });
      ReminderAlarms.instance.sync(list);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_items.isEmpty) _error = "Could not load reminders.";
      });
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleTaken(Map<String, dynamic> item) async {
    try {
      final res = await _dio.post(
        '/api/reminders/mark-taken',
        data: {"reminder_id": item["id"]},
      );
      final updated = Map<String, dynamic>.from(res.data['reminder']);
      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((r) => r["id"] == item["id"]);
        if (i != -1) _items[i] = updated;
      });
      ReminderAlarms.instance.sync(_items);
    } catch (_) {
      _toast("Could not save. Check your connection.");
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Reminder"),
        content: Text("Delete the reminder for ${item["medicine_name"]}?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              "Delete",
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _dio.delete('/api/reminders/${item["id"]}');
      if (!mounted) return;
      setState(() => _items.removeWhere((r) => r["id"] == item["id"]));
      ReminderAlarms.instance.sync(_items);
    } catch (_) {
      _toast("Could not delete. Check your connection.");
    }
  }

  Future<void> _openAdd() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const _AddReminderPage()));
    if (saved == true) _load(showSpinner: false);
  }

  Future<void> _openEdit(Map<String, dynamic> item) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _AddReminderPage(existing: item)),
    );
    if (saved == true) _load(showSpinner: false);
  }

  Future<void> _testAlert() async {
    final ok = await ReminderAlarms.instance.showTest();
    _toast(
      ok ? "Test alert sent. Look at your notification bar." : "Could not show an alert. Allow notifications for Smart Care in your phone settings.",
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
          "Reminders",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: "Test phone alert",
            onPressed: _testAlert,
            icon: Icon(Icons.notifications_active_outlined, color: c.primary),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: c.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text("Add"),
      ),
      body: SafeArea(
        child: _loading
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
                    ElevatedButton(
                      onPressed: _load,
                      child: const Text("Retry"),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: () => _load(showSpinner: false),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  children: [
                    _waterCard(c),
                    const SizedBox(height: 16),
                    ..._sections(c),
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _sections(AppColors c) {
    if (_items.isEmpty) return [_emptyState(c)];

    final today = dateKey(DateTime.now());
    final dueToday = <Map<String, dynamic>>[];
    final upcoming = <Map<String, dynamic>>[];
    final earlier = <Map<String, dynamic>>[];
    for (final r in _items) {
      final d = (r["dose_date"] ?? "").toString();
      if (d.isEmpty || d == today) {
        dueToday.add(r);
      } else if (d.compareTo(today) > 0) {
        upcoming.add(r);
      } else {
        earlier.add(r);
      }
    }
    int byTime(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a["dose_time"] ?? "99:99").toString().compareTo(
          (b["dose_time"] ?? "99:99").toString(),
        );
    dueToday.sort(byTime);

    final takenToday = dueToday.where((r) => r["taken"] == true).length;

    return [
      if (dueToday.isNotEmpty) ...[
        _sectionHeader(c, "Today", "$takenToday of ${dueToday.length} done"),
        ...dueToday.map((r) => _reminderCard(c, r)),
        const SizedBox(height: 8),
      ],
      if (upcoming.isNotEmpty) ...[
        _sectionHeader(c, "Upcoming", null),
        ...upcoming.map((r) => _reminderCard(c, r)),
        const SizedBox(height: 8),
      ],
      if (earlier.isNotEmpty) ...[
        _sectionHeader(c, "Earlier", null),
        ...earlier.map((r) => _reminderCard(c, r)),
      ],
    ];
  }

  Widget _sectionHeader(AppColors c, String title, String? trailing) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              color: c.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            ),
        ],
      ),
    );
  }

  Widget _waterCard(AppColors c) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_outlined, color: c.secondary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Water reminder",
                      style: TextStyle(
                        color: c.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      "A phone alert to drink water, between 8 AM and 8 PM.",
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _waterOn,
                activeTrackColor: c.primary,
                onChanged: (v) => _saveWater(on: v),
              ),
            ],
          ),
          if (_waterOn) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: DropdownButton<int>(
                value: _waterEvery,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                dropdownColor: c.surfaceContainerHigh,
                iconEnabledColor: c.primary,
                style: TextStyle(color: c.onSurface, fontSize: 13),
                items: const [
                  DropdownMenuItem(value: 1, child: Text("Every hour")),
                  DropdownMenuItem(value: 2, child: Text("Every 2 hours")),
                  DropdownMenuItem(value: 3, child: Text("Every 3 hours")),
                  DropdownMenuItem(value: 4, child: Text("Every 4 hours")),
                ],
                onChanged: (v) {
                  if (v != null) _saveWater(every: v);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _reminderCard(AppColors c, Map<String, dynamic> r) {
    final isDone = r["taken"] == true;
    final kind = (r["kind"] ?? "tablet").toString();
    final note = (r["note"] ?? "").toString();
    final subtitle = reminderSubtitle(r);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDone
              ? Colors.transparent
              : c.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(kindIcon(kind), color: c.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        r["medicine_name"] ?? "",
                        style: TextStyle(
                          color: c.onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        reminderKinds[kind] ?? "Other",
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                ),
                if (note.isNotEmpty)
                  Text(
                    note,
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                  ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _toggleTaken(r),
                icon: Icon(
                  isDone ? Icons.task_alt : Icons.check_circle_outline,
                  size: 16,
                  color: c.secondary,
                ),
                label: Text(
                  doneLabel(kind, isDone),
                  style: TextStyle(color: c.secondary, fontSize: 12),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: "Edit",
                    onPressed: () => _openEdit(r),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: c.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 14),
                  IconButton(
                    tooltip: "Delete",
                    onPressed: () => _delete(r),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: c.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(AppColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(Icons.event_note_outlined, color: c.primary, size: 36),
          const SizedBox(height: 12),
          Text(
            "No reminders yet",
            style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            "Tap Add to set a tablet, refill, doctor visit or any other reminder.",
            textAlign: TextAlign.center,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ---------- the Add reminder page ----------

/// Adds a reminder. When [existing] is given it edits that one reminder instead
/// (one dose of a tablet): its name, note, time, dose of the day and date.
class _AddReminderPage extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const _AddReminderPage({this.existing});

  @override
  State<_AddReminderPage> createState() => _AddReminderPageState();
}

class _AddReminderPageState extends State<_AddReminderPage> {
  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  String _kind = "tablet";
  bool _everyDay = true; // tablets only
  DateTime _date = DateTime.now();
  TimeOfDay? _time; // every type except tablets

  // Tablets: which doses of the day, each with its own time.
  final Set<String> _slots = {"morning"};
  final Map<String, TimeOfDay> _slotTimes = {
    "morning": const TimeOfDay(hour: 8, minute: 0),
    "afternoon": const TimeOfDay(hour: 14, minute: 0),
    "night": const TimeOfDay(hour: 21, minute: 0),
  };
  bool _saving = false;

  // Edit mode: the dose of the day for the one reminder being edited.
  String _editSlot = "morning";
  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    if (r == null) return;

    _kind = (r["kind"] ?? "tablet").toString();
    _titleCtrl.text = (r["medicine_name"] ?? "").toString();
    _noteCtrl.text = (r["note"] ?? "").toString();

    final slot = (r["slot"] ?? "").toString();
    if (_slotOrder.contains(slot)) _editSlot = slot;

    final t = RegExp(r'^(\d{1,2}):(\d{2})$')
        .firstMatch((r["dose_time"] ?? "").toString());
    if (t != null) {
      _time = TimeOfDay(
        hour: int.parse(t.group(1)!),
        minute: int.parse(t.group(2)!),
      );
    }

    final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
        .firstMatch((r["dose_date"] ?? "").toString());
    if (d != null) {
      _everyDay = false;
      _date = DateTime(
        int.parse(d.group(1)!),
        int.parse(d.group(2)!),
        int.parse(d.group(3)!),
      );
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String get _titleLabel {
    switch (_kind) {
      case "refill":
        return "Medicine to refill";
      case "appointment":
        return "Doctor or clinic";
      case "other":
        return "What to remember";
      default:
        return "Medicine name";
    }
  }

  String get _noteLabel {
    switch (_kind) {
      case "appointment":
        return "Place or notes (optional)";
      case "tablet":
        return "Notes, for example after food (optional)";
      default:
        return "Notes (optional)";
    }
  }

  bool get _needsDate => _kind != "tablet" || !_everyDay;

  bool get _canSave =>
      _titleCtrl.text.trim().isNotEmpty &&
      ((_kind == "tablet" && !_editing) ? _slots.isNotEmpty : _time != null) &&
      !_saving;

  String _hhmm(TimeOfDay t) =>
      "${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}";

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(now) ? now : _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 3),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (t != null) setState(() => _time = t);
  }

  Future<void> _pickSlotTime(String slot) async {
    final t = await showTimePicker(
      context: context,
      initialTime: _slotTimes[slot]!,
    );
    if (t != null) setState(() => _slotTimes[slot] = t);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      if (_editing) {
        final edit = <String, dynamic>{
          "medicine_name": _titleCtrl.text.trim(),
          "note": _noteCtrl.text.trim(),
          "dose_time": _hhmm(_time!),
          "dose_date": _needsDate ? dateKey(_date) : null,
          if (_kind == "tablet") "slot": _editSlot,
        };
        await ApiService().dio.put(
          '/api/reminders/${widget.existing!["id"]}',
          data: edit,
        );
        if (mounted) Navigator.pop(context, true);
        return;
      }

      final data = <String, dynamic>{
        "medicine_name": _titleCtrl.text.trim(),
        "kind": _kind,
        "dose_date": _needsDate ? dateKey(_date) : null,
        "note": _noteCtrl.text.trim(),
      };
      if (_kind == "tablet") {
        data["doses"] = [
          for (final s in _slotOrder)
            if (_slots.contains(s))
              {"slot": s, "dose_time": _hhmm(_slotTimes[s]!)},
        ];
      } else {
        data["dose_time"] = _hhmm(_time!);
      }
      await ApiService().dio.post('/api/reminders', data: data);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not save. Check your connection.")),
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
          _editing ? "Edit reminder" : "New reminder",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!_editing) ...[
              _label(c, "TYPE"),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in reminderKinds.entries)
                    ChoiceChip(
                      avatar: Icon(
                        kindIcon(e.key),
                        size: 16,
                        color: _kind == e.key
                            ? Colors.white
                            : c.onSurfaceVariant,
                      ),
                      label: Text(e.value),
                      selected: _kind == e.key,
                      showCheckmark: false,
                      selectedColor: c.primary,
                      backgroundColor: c.surfaceContainer,
                      labelStyle: TextStyle(
                        color: _kind == e.key ? Colors.white : c.onSurface,
                        fontSize: 12,
                      ),
                      onSelected: (_) => setState(() => _kind = e.key),
                    ),
                ],
              ),
              const SizedBox(height: 18),
            ],
            _field(c, _titleCtrl, _titleLabel, caps: true),
            const SizedBox(height: 12),
            _field(c, _noteCtrl, _noteLabel, caps: true),
            const SizedBox(height: 18),
            _label(c, "WHEN"),
            if (_kind == "tablet")
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        "Repeat every day",
                        style: TextStyle(color: c.onSurface, fontSize: 13),
                      ),
                    ),
                    Switch(
                      value: _everyDay,
                      activeTrackColor: c.primary,
                      onChanged: (v) => setState(() => _everyDay = v),
                    ),
                  ],
                ),
              ),
            if (_needsDate) ...[
              _pickerTile(
                c,
                Icons.calendar_today_outlined,
                _dateLabel(),
                _pickDate,
              ),
              const SizedBox(height: 10),
            ],
            if (_kind == "tablet" && !_editing)
              ..._doseRows(c)
            else ...[
              if (_kind == "tablet") ..._slotChoice(c),
              _pickerTile(
                c,
                Icons.access_time,
                _time == null ? "Choose time" : formatDoseTime(_hhmm(_time!)),
                _pickTime,
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _canSave ? _save : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _editing ? "Save changes" : "Save reminder",
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
            if (!_canSave && !_saving)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  "Enter a name and choose a time to save.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Edit mode: pick which dose of the day this one reminder is.
  List<Widget> _slotChoice(AppColors c) {
    return [
      _label(c, "DOSE OF THE DAY"),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in _slotOrder)
            ChoiceChip(
              label: Text(_slotNames[s]!),
              selected: _editSlot == s,
              showCheckmark: false,
              selectedColor: c.primary,
              backgroundColor: c.surfaceContainer,
              labelStyle: TextStyle(
                color: _editSlot == s ? Colors.white : c.onSurface,
                fontSize: 12,
              ),
              onSelected: (_) => setState(() => _editSlot = s),
            ),
        ],
      ),
      const SizedBox(height: 10),
    ];
  }

  // One row per dose of the day: tick it and set the time from the prescription.
  List<Widget> _doseRows(AppColors c) {
    return [
      const SizedBox(height: 8),
      _label(c, "DOSES PER DAY"),
      for (final s in _slotOrder)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Checkbox(
                value: _slots.contains(s),
                activeColor: c.primary,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _slots.add(s);
                  } else {
                    _slots.remove(s);
                  }
                }),
              ),
              Expanded(
                child: Text(
                  _slotNames[s]!,
                  style: TextStyle(color: c.onSurface, fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: _slots.contains(s) ? () => _pickSlotTime(s) : null,
                icon: const Icon(Icons.access_time, size: 16),
                label: Text(formatDoseTime(_hhmm(_slotTimes[s]!))),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(left: 4, top: 2),
        child: Text(
          "Tick the doses in your prescription and set a time for each.",
          style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
        ),
      ),
    ];
  }

  String _dateLabel() {
    final rel = formatDoseDate(dateKey(_date));
    return rel == "Today" || rel == "Tomorrow"
        ? "$rel, ${_fullDate(_date)}"
        : _fullDate(_date);
  }

  String _fullDate(DateTime d) => "${d.day} ${_months[d.month - 1]} ${d.year}";

  Widget _label(AppColors c, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: c.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _field(
    AppColors c,
    TextEditingController ctrl,
    String label, {
    bool caps = false,
  }) {
    return TextField(
      controller: ctrl,
      onChanged: (_) => setState(() {}),
      textCapitalization: caps
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      style: TextStyle(color: c.onSurface),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: c.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _pickerTile(
    AppColors c,
    IconData icon,
    String text,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: c.primary, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: c.onSurface, fontSize: 13),
              ),
            ),
            Icon(Icons.chevron_right, color: c.onSurfaceVariant, size: 18),
          ],
        ),
      ),
    );
  }
}
