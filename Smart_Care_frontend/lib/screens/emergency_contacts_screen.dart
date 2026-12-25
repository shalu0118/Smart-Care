import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_colors.dart';

/// Family members the user can call in an emergency (up to 5, 3 recommended).
/// Talks to /api/emergency/contacts.
class EmergencyContactsScreen extends StatefulWidget {
  final Dio dio;

  const EmergencyContactsScreen({super.key, required this.dio});

  @override
  State<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  static const _url = '/api/emergency/contacts';

  List<Map<String, dynamic>> _contacts = [];
  int _max = 5;
  int _min = 3;
  bool _loading = true;
  String? _error;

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
      final res = await widget.dio.get(_url);
      final list = (res.data['contacts'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _max = (res.data['max_contacts'] as int?) ?? 5;
        _min = (res.data['recommended_min'] as int?) ?? 3;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load emergency contacts.';
        _loading = false;
      });
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // The server sends a clear message for problems like a repeated number.
  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] is String) {
        return data['message'] as String;
      }
    }
    return 'Could not save. Check your connection.';
  }

  Future<void> _call(String phone) async {
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!ok && mounted) _message('Could not open the dialer.');
    } catch (_) {
      if (mounted) _message('Could not open the dialer.');
    }
  }

  Future<void> _openForm(AppColors c, {Map<String, dynamic>? existing}) async {
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final relCtrl = TextEditingController(
      text: existing?['relationship'] ?? '',
    );
    final phoneCtrl = TextEditingController(text: existing?['phone'] ?? '');
    String? formError;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: c.surfaceContainer,
          title: Text(
            existing == null ? 'Add emergency contact' : 'Edit contact',
            style: TextStyle(
              color: c.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: c.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Name',
                    hintStyle: TextStyle(color: c.onSurfaceVariant),
                  ),
                ),
                TextField(
                  controller: relCtrl,
                  maxLength: 30,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: c.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Relationship, for example Mother',
                    hintStyle: TextStyle(color: c.onSurfaceVariant),
                  ),
                ),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 16,
                  style: TextStyle(color: c.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Phone number',
                    hintStyle: TextStyle(color: c.onSurfaceVariant),
                  ),
                ),
                if (formError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final phone = phoneCtrl.text.replaceAll(
                  RegExp(r'[\s\-()]'),
                  '',
                );
                if (name.isEmpty) {
                  setLocal(() => formError = 'Enter a name.');
                  return;
                }
                if (!RegExp(r'^\+?\d{7,15}$').hasMatch(phone)) {
                  setLocal(
                    () => formError =
                        'Enter a valid phone number, 7 to 15 digits.',
                  );
                  return;
                }
                Navigator.pop(ctx, {
                  'name': name,
                  'relationship': relCtrl.text.trim(),
                  'phone': phone,
                });
              },
              child: Text(existing == null ? 'Add' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;

    try {
      if (existing == null) {
        await widget.dio.post(_url, data: result);
      } else {
        await widget.dio.put('$_url/${existing['id']}', data: result);
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      _message(_errorText(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> contact) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove contact'),
        content: Text(
          'Remove ${contact['name']} from your emergency contacts?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Remove',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await widget.dio.delete('$_url/${contact['id']}');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _message('Could not remove. Check your connection.');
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
          'Emergency Contacts',
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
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
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Family members you can call quickly in an emergency.',
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_contacts.length} of $_max contacts added',
                    style: TextStyle(
                      color: c.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_contacts.length < _min)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Add at least $_min contacts so someone can always be reached.',
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  for (final contact in _contacts) _contactTile(c, contact),
                  const SizedBox(height: 8),
                  if (_contacts.length < _max)
                    OutlinedButton.icon(
                      onPressed: () => _openForm(c),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.primary,
                        side: BorderSide(color: c.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: const Text('Add emergency contact'),
                    )
                  else
                    Center(
                      child: Text(
                        'You have added the maximum of $_max contacts.',
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _contactTile(AppColors c, Map<String, dynamic> contact) {
    final relationship = (contact['relationship'] ?? '').toString();
    final phone = contact['phone'].toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.only(left: 12, top: 4, bottom: 4),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.person_outline, color: c.secondary, size: 18),
            ),
            const SizedBox(width: 12),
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
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: c.onSurfaceVariant, size: 20),
              onSelected: (v) {
                if (v == 'edit') _openForm(c, existing: contact);
                if (v == 'delete') _delete(contact);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Remove')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
