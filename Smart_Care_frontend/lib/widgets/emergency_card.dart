import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_colors.dart';
import '../screens/emergency_contacts_screen.dart';

/// Shown when the symptom checker or the chatbot detects a possible emergency.
/// A Call 112 button, then the user's emergency contacts with a call button each.
class EmergencyCard extends StatefulWidget {
  final Dio dio;

  const EmergencyCard({super.key, required this.dio});

  @override
  State<EmergencyCard> createState() => _EmergencyCardState();
}

class _EmergencyCardState extends State<EmergencyCard> {
  List<Map<String, dynamic>> _contacts = [];
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.dio.get('/api/emergency/contacts');
      final list = (res.data['contacts'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _loaded = true;
        _failed = false;
      });
    } catch (_) {
      // The 112 button still works without the contacts.
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _failed = true;
      });
    }
  }

  Future<void> _call(String number) async {
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: number));
      if (!ok && mounted) _message('Could not open the dialer.');
    } catch (_) {
      if (mounted) _message('Could not open the dialer.');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addContacts() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmergencyContactsScreen(dio: widget.dio),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    const red = Colors.redAccent;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: red.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: red, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'This may be an emergency',
                  style: TextStyle(
                    color: red,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Call 112 now, or ask someone near you to call. Do not wait for the app to finish.',
            style: TextStyle(color: c.onSurface, fontSize: 12),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _call('112'),
              style: ElevatedButton.styleFrom(
                backgroundColor: red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.call, size: 18),
              label: const Text(
                'Call 112',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_loaded && !_failed) ...[
            const SizedBox(height: 12),
            if (_contacts.isEmpty)
              TextButton.icon(
                onPressed: _addContacts,
                icon: Icon(Icons.person_add_alt, size: 16, color: c.primary),
                label: Text(
                  'Add emergency contacts',
                  style: TextStyle(color: c.primary, fontSize: 12),
                ),
              )
            else ...[
              Text(
                'CALL A FAMILY MEMBER',
                style: TextStyle(
                  color: c.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),
              for (final contact in _contacts) _contactRow(c, contact),
            ],
          ],
        ],
      ),
    );
  }

  Widget _contactRow(AppColors c, Map<String, dynamic> contact) {
    final relationship = (contact['relationship'] ?? '').toString();
    final phone = contact['phone'].toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact['name'].toString(),
                    style: TextStyle(
                      color: c.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    relationship.isEmpty ? phone : '$relationship, $phone',
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Call ${contact['name']}',
              icon: Icon(Icons.call, color: c.primary, size: 20),
              onPressed: () => _call(phone),
            ),
          ],
        ),
      ),
    );
  }
}
