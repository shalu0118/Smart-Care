import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

const String _contactEmail = "smartcare.medguide@gmail.com";

/// Privacy Policy and Terms of Use.
/// The tick box unlocks only after the user scrolls to the end.
/// Pops with true when the user agrees.
class PolicyScreen extends StatefulWidget {
  const PolicyScreen({super.key});

  @override
  State<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends State<PolicyScreen> {
  final _scroll = ScrollController();
  bool _reachedEnd = false;
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_checkEnd);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkEnd());
  }

  void _checkEnd() {
    if (_reachedEnd || !_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 24) {
      setState(() => _reachedEnd = true);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _title(AppColors c, String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(
      text,
      style: TextStyle(
        color: c.onSurface,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _heading(AppColors c, String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        color: c.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _para(AppColors c, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, height: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          "Privacy Policy and Terms",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _para(c, "Last updated: December 2026"),

                      _title(c, "Privacy Policy"),
                      _heading(c, "1. About Smart Care"),
                      _para(
                        c,
                        "Smart Care is a health information app that helps you understand prescriptions, check symptoms, track reminders and keep your health records in one place. Questions about this policy can be sent to $_contactEmail.",
                      ),

                      _heading(c, "2. What we collect"),
                      _para(
                        c,
                        "Account details: your name, email address, age and password. Your password is stored in a scrambled form and cannot be read by us.",
                      ),
                      _para(
                        c,
                        "Health profile: height, weight, allergies, existing conditions and current medicines, if you enter them.",
                      ),
                      _para(
                        c,
                        "Things you add while using the app: symptom descriptions, chat messages, the medicines read from your prescription photos, uploaded health records, reminders, water intake, vitals, appointments, emergency contacts and your app settings.",
                      ),
                      _para(
                        c,
                        "If you connect a smartwatch through Health Connect and give permission, we read your heart rate and blood oxygen readings.",
                      ),

                      _heading(c, "3. How we use it"),
                      _para(
                        c,
                        "We use your information only to run the features of the app: explaining your prescriptions, checking medicines against your allergies, conditions and current medicines, suggesting meals, sending reminders and showing your history. We do not sell your information.",
                      ),

                      _heading(
                        c,
                        "4. Other services that receive some of your data",
                      ),
                      _para(
                        c,
                        "Chat assistant: when you chat with the assistant, the text you type and the last few messages of the conversation are sent to Google's Gemini service so it can reply. Your saved health profile is not sent to it. Please do not type information you want to keep private.",
                      ),
                      _para(
                        c,
                        "Translation: when the app language is not English, the text of your messages and the app's replies is sent to Google Translate, or to MyMemory if that is busy, to be translated.",
                      ),
                      _para(
                        c,
                        "Medicine safety checks: medicine names are sent to openFDA, a public medicine label database. The comparison with your profile is done on our server.",
                      ),
                      _para(
                        c,
                        "Password reset: your email address and a one-time code are sent through Gmail when you ask to reset your password.",
                      ),
                      _para(
                        c,
                        "Prescription photos are read on our own server and deleted right after. They are not sent to these services. Files you upload to your records are kept until you delete them or your account. Your last ten chats are also saved on your phone.",
                      ),

                      _heading(c, "5. Storage and protection"),
                      _para(
                        c,
                        "Your data is stored on the Smart Care server. Each account can only open its own data. Logins use secure tokens, and repeated login or reset attempts are limited. No system is perfectly secure, so please use a strong password and keep it private.",
                      ),

                      _heading(c, "6. Deleting your data"),
                      _para(
                        c,
                        "You can delete your account at any time in Profile and Settings by tapping Delete my account and entering your password. This permanently removes your account, health profile, records and uploaded files, reminders, prescriptions, chats, appointments, emergency contacts and settings. It cannot be undone. You can also write to $_contactEmail to ask for your data to be deleted or for a copy of it.",
                      ),

                      _title(c, "Terms of Use"),
                      _heading(c, "7. Not medical advice"),
                      _para(
                        c,
                        "Smart Care gives general health information only. It does not diagnose, treat or replace a doctor or pharmacist. Prescription scanning can make mistakes, especially with handwriting, so always check medicines and doses with your doctor or pharmacist before taking them. Never delay or skip medical care because of something shown in this app.",
                      ),
                      _heading(c, "8. In an emergency"),
                      _para(
                        c,
                        "If you or someone else has chest pain, trouble breathing, heavy bleeding, fainting or signs of a stroke, call 112 immediately. Do not wait for the app.",
                      ),
                      _heading(c, "9. Your account"),
                      _para(
                        c,
                        "Keep your password private and give correct information. You are responsible for what happens under your account. Do not misuse the app, try to break into other accounts, or upload files that are not yours to share.",
                      ),
                      _heading(c, "10. Changes and contact"),
                      _para(
                        c,
                        "We may update this policy and these terms as the app changes. The date at the top shows the latest version. For any question, write to $_contactEmail.",
                      ),
                      const SizedBox(height: 12),
                      _para(c, "End of document."),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              decoration: BoxDecoration(
                color: c.surfaceContainer,
                border: Border(top: BorderSide(color: c.cardBorder)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_reachedEnd)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        "Scroll to the end to continue",
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  CheckboxListTile(
                    value: _agreed,
                    onChanged: _reachedEnd
                        ? (v) => setState(() => _agreed = v ?? false)
                        : null,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      "I have read and agree to the Privacy Policy and Terms of Use",
                      style: TextStyle(color: c.onSurface, fontSize: 13),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: (_reachedEnd && _agreed)
                        ? () => Navigator.of(context).pop(true)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primaryContainer,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text(
                      "Agree and continue",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
