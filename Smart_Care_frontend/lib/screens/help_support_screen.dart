import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const List<(String, String)> _steps = [
    (
      "Complete your medical profile",
      "Open Profile & Settings and tap Edit Medical Profile. Add your allergies, conditions and current medicines so safety checks fit you.",
    ),
    (
      "Scan a prescription",
      "On Home, tap Scan Prescription. Take a clear, well lit photo, then review the medicines and their safety results.",
    ),
    (
      "Check your symptoms",
      "Open Symptom Check, type or speak how you feel, and tap Evaluate.",
    ),
    (
      "Book a consultant",
      "Tap Book Consult on Home, or use the button under a symptom result. Pick a doctor, a date and a time.",
    ),
    (
      "Set reminders",
      "Open the Reminders tab to add medicine, refill and doctor visit reminders.",
    ),
    (
      "Ask the chatbot",
      "Open the Chatbot tab to ask about symptoms or medicines in your own language.",
    ),
  ];

  static const List<(String, String)> _faqs = [
    (
      "Is SmartCare a doctor?",
      "No. SmartCare gives educational guidance and estimates. It does not diagnose or treat any condition. Always confirm with a qualified doctor or pharmacist.",
    ),
    (
      "Why did my prescription scan miss some medicines?",
      "Messy handwriting is hard to read. Take the photo again in good light, keep the page flat and fill the frame with the prescription.",
    ),
    (
      "How does the medicine safety check work?",
      "SmartCare looks up each medicine in the openFDA database and compares it with your allergies, conditions and current medicines. If you see a warning, ask your doctor or pharmacist before taking the medicine.",
    ),
    (
      "How do I change the app language?",
      "Open Profile & Settings, then App Language.",
    ),
    (
      "How do I book a consultant?",
      "Tap Book Consult on Home, choose a doctor, then pick a date and a time slot.",
    ),
    (
      "Who can see my health data?",
      "Your data is tied to your account. You decide what to share in Profile & Settings, then Privacy & Permissions.",
    ),
    (
      "What does \"Could not reach server\" mean?",
      "The app cannot connect right now. Check your internet connection and try again.",
    ),
    (
      "How do I sign out?",
      "Open Profile & Settings and tap Sign Out at the bottom.",
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          "Help & Support",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Emergency notice
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "In an emergency, call 112 right away. Do not wait for the app. SmartCare does not replace a doctor or emergency services.",
                        style: TextStyle(color: c.onSurface, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              _sectionHeader(c, "Getting started"),
              Container(
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < _steps.length; i++)
                      _stepRow(c, i + 1, _steps[i].$1, _steps[i].$2),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              _sectionHeader(c, "Frequently asked questions"),
              Container(
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: Column(
                    children: [
                      for (final f in _faqs)
                        ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            14,
                            0,
                            14,
                            12,
                          ),
                          expandedCrossAxisAlignment: CrossAxisAlignment.start,
                          iconColor: c.primary,
                          collapsedIconColor: c.onSurfaceVariant,
                          title: Text(
                            f.$1,
                            style: TextStyle(
                              color: c.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          children: [
                            Text(
                              f.$2,
                              style: TextStyle(
                                color: c.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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

  Widget _stepRow(AppColors c, int number, String title, String body) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Text(
              "$number",
              style: TextStyle(
                color: c.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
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
                  body,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
