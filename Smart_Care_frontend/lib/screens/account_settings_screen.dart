import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/theme_notifier.dart';
import '../services/api_service.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'accessibility_screen.dart';
import 'notification_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'connected_devices_screen.dart';
import 'language_settings_screen.dart';
import 'storage_settings_screen.dart';
import 'help_support_screen.dart';

import 'package:dio/dio.dart';

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _user;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ApiService().getCurrentUser();
      setState(() {
        _user = response.data["user"];
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = "Could not load account details.";
        _isLoading = false;
      });
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Sign Out"),
        content: const Text("Are you sure you want to sign out of SmartCare ?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              "Sign Out",
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ApiService().clearToken();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _deleteAccount() async {
    final passwordController = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Account"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "This permanently deletes your account, health profile, records, reminders and chats. It cannot be undone.",
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                hintText: "Enter your password",
              ),
            ),
          ],
        ),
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

    if (confirm != true || !mounted) return;
    final password = passwordController.text;
    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Enter your password to delete the account."),
        ),
      );
      return;
    }

    try {
      await ApiService().deleteAccount(password);
      await ApiService().clearToken();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final message = (data is Map && data["message"] != null)
          ? data["message"].toString()
          : "Could not delete the account. Please try again.";
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final themeNotifier = context.watch<ThemeNotifier>();

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          "Profile & Settings",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: _isLoading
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
                    onPressed: _loadUser,
                    child: const Text("Retry"),
                  ),
                ],
              ),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar + name
                    Center(
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.surfaceContainerHigh,
                              border: Border.all(color: c.primary, width: 2),
                            ),
                            child: Icon(
                              Icons.person,
                              color: c.primary,
                              size: 40,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _user?["name"] ?? "Unknown",
                            style: TextStyle(
                              color: c.onSurface,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _user?["email"] ?? "",
                            style: TextStyle(
                              color: c.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final saved = await Navigator.of(context)
                                  .push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          EditProfileScreen(user: _user!),
                                    ),
                                  );
                              if (saved == true) _loadUser();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.primary,
                              side: BorderSide(color: c.primary),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            icon: const Icon(Icons.edit_note, size: 18),
                            label: const Text("Edit Medical Profile"),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Account Info — real data from backend
                    _sectionHeader(c, "Account Information"),
                    _infoCard(c, [
                      _infoRow(
                        c,
                        Icons.cake_outlined,
                        "Age",
                        _user?["age"]?.toString() ?? "Not set",
                      ),
                      _infoRow(
                        c,
                        Icons.height,
                        "Height",
                        _user?["height"] != null
                            ? "${_user!["height"]} cm"
                            : "Not set",
                      ),
                      _infoRow(
                        c,
                        Icons.monitor_weight_outlined,
                        "Weight",
                        _user?["weight"] != null
                            ? "${_user!["weight"]} kg"
                            : "Not set",
                      ),
                    ]),
                    const SizedBox(height: 16),

                    _sectionHeader(c, "Medical Information"),
                    _infoCard(c, [
                      _infoRow(
                        c,
                        Icons.warning_amber_outlined,
                        "Allergies",
                        _user?["allergies"] ?? "None listed",
                      ),
                      _infoRow(
                        c,
                        Icons.favorite_border,
                        "Existing Conditions",
                        _user?["existing_conditions"] ?? "None listed",
                      ),
                      _infoRow(
                        c,
                        Icons.medication_outlined,
                        "Current Medications",
                        _user?["current_medications"] ?? "None listed",
                      ),
                    ]),
                    const SizedBox(height: 20),

                    // Settings — placeholder rows
                    _sectionHeader(c, "App Preferences"),
                    _settingsCard(c, [
                      _settingsRow(
                        c,
                        Icons.palette_outlined,
                        "Appearance Theme",
                        themeNotifier.isDark ? "Dark Mode" : "Light Mode",
                        onTap: () =>
                            context.read<ThemeNotifier>().toggleTheme(),
                      ),
                      _settingsRow(
                        c,
                        Icons.notifications_active_outlined,
                        "Notifications & Alerts",
                        "Manage",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => NotificationSettingsScreen(
                              dio: ApiService().dio,
                            ),
                          ),
                        ),
                      ),
                      _settingsRow(
                        c,
                        Icons.translate,
                        "App Language",
                        "English",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                LanguageSettingsScreen(dio: ApiService().dio),
                          ),
                        ),
                      ),
                      _settingsRow(
                        c,
                        Icons.accessibility_new,
                        "Accessibility",
                        "",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                AccessibilityScreen(dio: ApiService().dio),
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    _sectionHeader(c, "Security & Privacy"),
                    _settingsCard(c, [
                      _settingsRow(
                        c,
                        Icons.shield_outlined,
                        "Privacy & Permissions",
                        "",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                PrivacySettingsScreen(dio: ApiService().dio),
                          ),
                        ),
                      ),
                      _settingsRow(
                        c,
                        Icons.devices_other_outlined,
                        "Connected Devices",
                        "",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ConnectedDevicesScreen(dio: ApiService().dio),
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    _sectionHeader(c, "System"),
                    _settingsCard(c, [
                      _settingsRow(
                        c,
                        Icons.storage_outlined,
                        "Storage & Offline Data",
                        "",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                StorageSettingsScreen(dio: ApiService().dio),
                          ),
                        ),
                      ),
                      _settingsRow(
                        c,
                        Icons.system_update_outlined,
                        "App Version",
                        "v1.0.0",
                        onTap: null,
                      ),
                      _settingsRow(
                        c,
                        Icons.support_agent_outlined,
                        "Help & Support",
                        "",
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const HelpSupportScreen(),
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _logout,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.withValues(alpha: 0.12),
                          foregroundColor: Colors.redAccent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.logout),
                        label: const Text(
                          "Sign Out of SmartCare ",
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: _deleteAccount,
                        child: const Text(
                          "Delete my account",
                          style: TextStyle(color: Colors.redAccent),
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

  Widget _infoCard(AppColors c, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _infoRow(AppColors c, IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: c.primary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: c.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsCard(AppColors c, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _settingsRow(
    AppColors c,
    IconData icon,
    String title,
    String trailing, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: c.secondary, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (trailing.isNotEmpty) ...[
              Text(trailing, style: TextStyle(color: c.primary, fontSize: 11)),
              const SizedBox(width: 6),
            ],
            if (onTap != null)
              Icon(Icons.chevron_right, color: c.onSurfaceVariant, size: 18),
          ],
        ),
      ),
    );
  }
}
