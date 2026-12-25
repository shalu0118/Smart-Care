import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/theme_notifier.dart';
import 'symptom_check_screen.dart';
import '../models/user_model.dart';
import 'prescription_scan_screen.dart';
import 'notifications_screen.dart';
import 'account_settings_screen.dart';
import 'chatbot_screen.dart';
import 'reminders_screen.dart';
import '../services/api_service.dart';
import '../services/reminder_alarms.dart';
import 'book_consultant_screen.dart';
import '../services/health_service.dart';
import '../services/record_files.dart';
import 'records_screen.dart';
import 'meal_recommendations_screen.dart';

class HomeScreen extends StatefulWidget {
  final UserModel user;
  const HomeScreen({super.key, required this.user});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Map<String, dynamic>> _reminders = [];
  bool _remindersLoading = true;
  bool _remindersFailed = false;
  double _waterLiters = 0;
  double _maxWater = 2.5; // the goal, loaded from the backend
  bool _waterBusy = false;
  int _navIndex = 0;
  Map<String, dynamic>? _meals;
  int? _heartRate;
  int? _spo2;
  bool _vitalsBusy = false;
  String _vitalsNote = "Watch not connected";
  List<Map<String, dynamic>> _latestRecords = [];
  bool _recordsLoading = true;
  bool _recordsFailed = false;

  @override
  void initState() {
    super.initState();
    _loadReminders();
    _loadWater();
    _loadMeals();
    _loadRecords();
  }

  Future<void> _loadReminders() async {
    try {
      final res = await ApiService().dio.get('/api/reminders');
      final list = (res.data['reminders'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _reminders = list;
        _remindersLoading = false;
        _remindersFailed = false;
      });
      ReminderAlarms.instance.sync(list);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _remindersLoading = false;
        _remindersFailed = true;
      });
    }
  }

  Future<void> _toggleTaken(Map<String, dynamic> item) async {
    try {
      final res = await ApiService().dio.post(
        '/api/reminders/mark-taken',
        data: {"reminder_id": item["id"]},
      );
      final updated = Map<String, dynamic>.from(res.data['reminder']);
      if (!mounted) return;
      setState(() {
        final i = _reminders.indexWhere((r) => r["id"] == item["id"]);
        if (i != -1) _reminders[i] = updated;
      });
      ReminderAlarms.instance.sync(_reminders);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not save. Check your connection.")),
      );
    }
  }

  Future<void> _openReminders() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const RemindersScreen()));
    if (!mounted) return;
    setState(() => _navIndex = 0);
    _loadReminders();
  }

  Future<void> _loadRecords() async {
    try {
      final res = await ApiService().dio.get('/api/records');
      final list = (res.data['records'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      // newest upload first (the server puts highlighted records on top)
      list.sort(
        (a, b) => (b['uploaded_at'] ?? '').toString().compareTo(
          (a['uploaded_at'] ?? '').toString(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latestRecords = list.take(2).toList();
        _recordsLoading = false;
        _recordsFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recordsLoading = false;
        _recordsFailed = true;
      });
    }
  }

  Future<void> _openRecords() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecordsScreen(dio: ApiService().dio)),
    );
    if (!mounted) return;
    setState(() => _navIndex = 0);
    _loadRecords();
  }

  Future<void> _openRecordFile(Map<String, dynamic> record) async {
    final problem = await RecordFiles.open(ApiService().dio, record);
    if (!mounted || problem == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(problem)));
  }

  Future<void> _shareRecordFile(Map<String, dynamic> record) async {
    final problem = await RecordFiles.share(ApiService().dio, record);
    if (!mounted || problem == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(problem)));
  }

  void _applyHydration(dynamic h) {
    _waterLiters = (h['liters'] as num).toDouble();
    _maxWater = (h['goal_liters'] as num).toDouble();
  }

  Future<void> _loadWater() async {
    try {
      final res = await ApiService().dio.get('/api/hydration/today');
      if (!mounted) return;
      setState(() => _applyHydration(res.data['hydration']));
    } catch (_) {}
  }

  Future<void> _addWater() async {
    if (_waterBusy || _waterLiters >= _maxWater) return;
    setState(() => _waterBusy = true);
    try {
      final res = await ApiService().dio.post(
        '/api/hydration/add-water',
        data: {"amount_liters": 0.25},
      );
      if (!mounted) return;
      setState(() => _applyHydration(res.data['hydration']));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not save. Check your connection.")),
      );
    } finally {
      if (mounted) setState(() => _waterBusy = false);
    }
  }

  Future<void> _syncWatch() async {
    if (_vitalsBusy) return;
    setState(() => _vitalsBusy = true);
    try {
      final ok = await HealthService.instance.connect();
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Health Connect permission was not given."),
          ),
        );
        return;
      }
      final v = await HealthService.instance.latest();
      if (!mounted) return;
      setState(() {
        _heartRate = v["heart_rate"];
        _spo2 = v["spo2"];
        _vitalsNote = (_heartRate == null && _spo2 == null)
            ? "No watch data yet. Sync NoiseFit and try again."
            : "Health Connect • Updated just now";
      });
      if (_heartRate != null || _spo2 != null) {
        await ApiService().syncVitals(heartRate: _heartRate, spo2: _spo2);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not read watch data.")),
      );
    } finally {
      if (mounted) setState(() => _vitalsBusy = false);
    }
  }

  Future<void> _loadMeals() async {
    try {
      final res = await ApiService().getMealRecommendations();
      if (!mounted) return;
      setState(
        () => _meals = Map<String, dynamic>.from(res.data['recommendations']),
      );
    } catch (_) {}
  }

  Future<void> _openMeals() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MealRecommendationsScreen()),
    );
    if (!mounted) return;
    _loadMeals();
  }

  void _comingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$feature — coming in a later module")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final themeNotifier = context.watch<ThemeNotifier>();
    final waterPct = ((_waterLiters / _maxWater) * 100).round();

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.favorite, color: c.primary, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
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
                  "Home",
                  style: TextStyle(
                    color: c.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              themeNotifier.isDark ? Icons.light_mode : Icons.dark_mode,
              color: c.onSurfaceVariant,
            ),
            onPressed: () => context.read<ThemeNotifier>().toggleTheme(),
          ),
          IconButton(
            icon: Icon(Icons.notifications_outlined, color: c.onSurfaceVariant),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Greeting row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AccountSettingsScreen(),
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 24,
                          backgroundColor: c.surfaceContainerHigh,
                          child: Icon(Icons.person, color: c.primary),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Hello, ${widget.user.name} 👋",
                            style: TextStyle(
                              color: c.onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            "Ready for your daily check-in",
                            style: TextStyle(
                              color: c.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Vitals card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _vitalsNote,
                            style: TextStyle(
                              color: c.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _vitalsBusy ? null : _syncWatch,
                          icon: const Icon(Icons.sync, size: 14),
                          label: Text(
                            _vitalsBusy ? "Syncing..." : "Sync watch",
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _vitalTile(
                          c,
                          "Heart Rate",
                          _heartRate?.toString() ?? "--",
                          "BPM",
                          Icons.favorite,
                          _heartRate == null ? "No data" : "From watch",
                        ),
                        const SizedBox(width: 8),
                        _vitalTile(
                          c,
                          "SpO2",
                          _spo2?.toString() ?? "--",
                          "%",
                          Icons.air,
                          _spo2 == null ? "No data" : "From watch",
                        ),
                        const SizedBox(width: 8),
                        _vitalTile(
                          c,
                          "Sugar",
                          "104",
                          "mg/dL",
                          Icons.bloodtype,
                          "Fasting Norm",
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Care capabilities
              Text(
                "Care Capabilities",
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _actionCard(
                    c,
                    "Scan Prescription",
                    "Scan & analyze",
                    Icons.document_scanner_outlined,
                    "Live",
                    onTap: () => Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) => const PrescriptionScanScreen(),
                          ),
                        )
                        .then((_) {
                          if (mounted) _loadReminders();
                        }),
                  ),
                  const SizedBox(width: 8),
                  _actionCard(
                    c,
                    "Symptom Check",
                    "Disease predictor",
                    Icons.health_and_safety_outlined,
                    "Live",
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const SymptomCheckScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _actionCard(
                    c,
                    "Book Consult",
                    "Telehealth visits",
                    Icons.calendar_month_outlined,
                    "Instant",
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const BookConsultantScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Daily care schedule
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.alarm, color: c.primary, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          "Daily Care Schedule",
                          style: TextStyle(
                            color: c.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // medicine reminders
                    _reminderSection(c),
                    const SizedBox(height: 10),

                    // hydration
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.water_drop_outlined,
                                    color: c.secondary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Hydration Target",
                                        style: TextStyle(
                                          color: c.onSurface,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        "${_waterLiters.toStringAsFixed(2)}L / ${_maxWater}L ($waterPct%)",
                                        style: TextStyle(
                                          color: c.onSurfaceVariant,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              ElevatedButton.icon(
                                onPressed:
                                    _waterLiters < _maxWater && !_waterBusy
                                    ? _addWater
                                    : null,
                                icon: const Icon(Icons.add, size: 14),
                                label: Text(
                                  _waterLiters >= _maxWater
                                      ? "Goal reached"
                                      : "Glass",
                                  style: const TextStyle(fontSize: 11),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: c.secondaryContainer,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: waterPct / 100,
                              backgroundColor: c.surfaceContainerHigh,
                              color: c.primary,
                              minHeight: 6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Meals & food guide
              _mealsCard(c),
              const SizedBox(height: 20),

              // Recent records
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lock_outline, color: c.secondary, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          "Recent Medical Records",
                          style: TextStyle(
                            color: c.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _recordsSection(c),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: (i) {
          setState(() => _navIndex = i);
          if (i == 1) {
            _openReminders();
          } else if (i == 2) {
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ChatbotScreen()));
          } else if (i == 3) {
            _openRecords();
          }
        },

        backgroundColor: c.surfaceContainerLow,
        indicatorColor: c.primaryContainer.withValues(alpha: 0.2),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite),
            label: "Home",
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            label: "Reminders",
          ),
          NavigationDestination(
            icon: Icon(Icons.smart_toy_outlined),
            label: "Chatbot",
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_shared_outlined),
            label: "Records",
          ),
        ],
      ),
    );
  }

  Widget _recordsSection(AppColors c) {
    if (_recordsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_recordsFailed) {
      return Row(
        children: [
          Expanded(
            child: Text(
              "Could not load records.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
          ),
          TextButton(onPressed: _loadRecords, child: const Text("Retry")),
        ],
      );
    }
    if (_latestRecords.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.folder_open_outlined, color: c.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "No records yet.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _openRecords,
              child: const Text("Upload one"),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final r in _latestRecords)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: InkWell(
              onTap: () => _openRecordFile(r),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Icon(RecordFiles.iconFor(r), color: c.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (r["title"] ?? "").toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            RecordFiles.formatWhen(
                              r["uploaded_at"],
                              withTime: true,
                            ),
                            style: TextStyle(
                              color: c.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _shareRecordFile(r),
                      icon: Icon(
                        Icons.share_outlined,
                        size: 14,
                        color: c.primary,
                      ),
                      label: Text(
                        "Share",
                        style: TextStyle(color: c.primary, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _openRecords,
            child: const Text("View all"),
          ),
        ),
      ],
    );
  }

  Widget _mealsCard(AppColors c) {
    final avoid = List<String>.from(_meals?['avoid'] ?? []).take(3).toList();
    final eat = List<String>.from(_meals?['eat'] ?? []);

    return GestureDetector(
      onTap: _openMeals,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.restaurant_outlined, color: c.primary, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "Meals & Food Guide",
                    style: TextStyle(
                      color: c.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, color: c.onSurfaceVariant),
              ],
            ),
            const SizedBox(height: 12),
            if (_meals == null)
              Text(
                "Tap to see your food guide.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              )
            else ...[
              _mealLine(c, "AVOID", avoid, Colors.redAccent),
              const SizedBox(height: 10),
              _mealLine(c, "YOU CAN EAT", eat, c.secondary),
            ],
            const SizedBox(height: 10),
            Text(
              "Tap to see what you can have today",
              style: TextStyle(
                color: c.primary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mealLine(AppColors c, String label, List<String> items, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 4),
        if (items.isEmpty)
          Text(
            "Nothing specific for your profile.",
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
          )
        else
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                "• $i",
                style: TextStyle(color: c.onSurface, fontSize: 12),
              ),
            ),
      ],
    );
  }

  Widget _reminderSection(AppColors c) {
    if (_remindersLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_remindersFailed) {
      return Row(
        children: [
          Expanded(
            child: Text(
              "Could not load reminders.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
          ),
          TextButton(onPressed: _loadReminders, child: const Text("Retry")),
        ],
      );
    }
    if (_reminders.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.medication_outlined, color: c.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "No medicine reminders yet.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ),
            TextButton(onPressed: _openReminders, child: const Text("Add one")),
          ],
        ),
      );
    }

    final today = _reminders.where(isDueToday).toList();
    if (today.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.event_available_outlined, color: c.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Nothing due today.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _openReminders,
              child: const Text("View all"),
            ),
          ],
        ),
      );
    }
    final shown = today.take(3).toList();
    return Column(
      children: [
        for (final r in shown)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(kindIcon(r["kind"]), color: c.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r["medicine_name"] ?? "",
                        style: TextStyle(
                          color: c.onSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          decoration: r["taken"] == true
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      Text(
                        reminderSubtitle(r, withDate: false),
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _toggleTaken(r),
                  icon: Icon(
                    r["taken"] == true
                        ? Icons.task_alt
                        : Icons.check_circle_outline,
                    size: 16,
                    color: c.secondary,
                  ),
                  label: Text(
                    doneLabel(r["kind"], r["taken"] == true),
                    style: TextStyle(color: c.secondary, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        if (today.length > 3 || _reminders.length > today.length)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _openReminders,
              child: const Text("View all"),
            ),
          ),
      ],
    );
  }

  Widget _vitalTile(
    AppColors c,
    String label,
    String value,
    String unit,
    IconData icon,
    String status,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: c.primary, size: 14),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: c.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  unit,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 9),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: c.secondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(color: c.secondary, fontSize: 9),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionCard(
    AppColors c,
    String title,
    String subtitle,
    IconData icon,
    String tag, {
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 140,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: c.secondary, size: 17),
                  ),
                ],
              ),
              const Spacer(),

              const SizedBox(height: 6),
              Text(
                title,
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
