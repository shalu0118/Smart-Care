import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

class MealRecommendationsScreen extends StatefulWidget {
  const MealRecommendationsScreen({super.key});

  @override
  State<MealRecommendationsScreen> createState() =>
      _MealRecommendationsScreenState();
}

class _MealRecommendationsScreenState extends State<MealRecommendationsScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  static const _conditionLabels = {
    "diabetes": "Diabetes",
    "bp": "Blood pressure",
    "heart": "Heart",
    "cholesterol": "Cholesterol",
    "weight": "Weight management",
  };

  static const _slots = [
    ["breakfast", "Breakfast", Icons.free_breakfast_outlined],
    ["lunch", "Lunch", Icons.lunch_dining_outlined],
    ["snack", "Snack", Icons.cookie_outlined],
    ["dinner", "Dinner", Icons.dinner_dining_outlined],
  ];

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
      final res = await _api.getMealRecommendations();
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res.data["recommendations"]);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = "Could not load recommendations. Check your connection.";
        _loading = false;
      });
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
          "Meals & Health Tips",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(child: _body(c)),
    );
  }

  Widget _body(AppColors c) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text("Try again")),
            ],
          ),
        ),
      );
    }

    final d = _data!;
    final conditions = List<String>.from(d["conditions"] ?? []);
    final allergies = List<String>.from(d["allergies"] ?? []);
    final avoid = List<String>.from(d["avoid"] ?? []);
    final tips = List<String>.from(d["tips"] ?? []);
    final meals = Map<String, dynamic>.from(d["meals"] ?? {});
    final bmi = d["bmi"];

    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _profileCard(c, conditions, allergies, bmi),
            const SizedBox(height: 16),
            Text(
              "Today's meal plan",
              style: TextStyle(
                color: c.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            for (final s in _slots)
              _mealCard(
                c,
                s[1] as String,
                s[2] as IconData,
                List<String>.from(meals[s[0]] ?? []),
              ),
            if (avoid.isNotEmpty) ...[
              const SizedBox(height: 8),
              _listCard(c, "Foods to limit", Icons.block_outlined, avoid),
            ],
            const SizedBox(height: 12),
            _listCard(c, "Health tips", Icons.tips_and_updates_outlined, tips),
            const SizedBox(height: 12),
            Text(
              d["disclaimer"] ?? "",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileCard(
    AppColors c,
    List<String> conditions,
    List<String> allergies,
    dynamic bmi,
  ) {
    final empty = conditions.isEmpty && allergies.isEmpty;
    return Container(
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
          Text(
            "Based on your health profile",
            style: TextStyle(
              color: c.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (empty)
            Text(
              "No conditions or allergies saved. Add them in Profile & Settings to get a personalised plan.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in conditions)
                  _chip(c, _conditionLabels[x] ?? x, c.primary),
                for (final a in allergies)
                  _chip(c, "Allergy: $a", Colors.redAccent),
              ],
            ),
          if (bmi != null) ...[
            const SizedBox(height: 8),
            Text(
              "BMI: $bmi",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(AppColors c, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _mealCard(
    AppColors c,
    String title,
    IconData icon,
    List<String> items,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: c.secondary, size: 18),
          ),
          const SizedBox(width: 10),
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
                const SizedBox(height: 4),
                if (items.isEmpty)
                  Text(
                    "No suitable option found for your profile.",
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                  )
                else
                  for (final i in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        i,
                        style: TextStyle(color: c.onSurface, fontSize: 12),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listCard(
    AppColors c,
    String title,
    IconData icon,
    List<String> items,
  ) {
    return Container(
      width: double.infinity,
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
              Icon(icon, color: c.primary, size: 16),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                "• $i",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
