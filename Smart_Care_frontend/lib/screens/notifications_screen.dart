import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

/// The notification inbox. Loads from the Flask routes under /api/notifications.
/// (notification_settings_screen.dart is the settings page for alerts.)
class NotificationItem {
  final int id;
  final String category; // medication, clinical, system
  final String level; // info, warning, urgent
  final String title;
  final String message;
  final DateTime createdAt;
  bool isRead;

  NotificationItem({
    required this.id,
    required this.category,
    required this.level,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.isRead,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> j) {
    // The server sends UTC time without a zone marker.
    var raw = j['created_at'] as String;
    if (!raw.endsWith('Z') && !raw.contains('+')) raw = '${raw}Z';
    return NotificationItem(
      id: j['id'] as int,
      category: (j['category'] ?? 'system') as String,
      level: (j['level'] ?? 'info') as String,
      title: j['title'] as String,
      message: j['message'] as String,
      createdAt: DateTime.parse(raw).toLocal(),
      isRead: (j['is_read'] ?? false) as bool,
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _dio = ApiService().dio;

  List<NotificationItem> _items = [];
  bool _loading = true;
  String? _error;

  String _activeFilter = "all";
  bool _selectMode = false;
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await _dio.get('/api/notifications');
      final list = (res.data['notifications'] as List)
          .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_items.isEmpty) _error = "Could not load notifications.";
      });
    }
  }

  List<NotificationItem> get _filteredItems {
    if (_activeFilter == "all") return _items;
    return _items.where((i) => i.category == _activeFilter).toList();
  }

  int get _unread => _items.where((i) => !i.isRead).length;

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _confirm(String title, String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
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
    return ok == true;
  }

  // ---------- actions ----------

  Future<void> _markRead(List<int> ids) async {
    setState(() {
      for (final i in _items) {
        if (ids.contains(i.id)) i.isRead = true;
      }
    });
    try {
      await _dio.post('/api/notifications/read', data: {"ids": ids});
    } catch (_) {
      _toast("Could not save. Check your connection.");
      _load(showSpinner: false);
    }
  }

  Future<void> _markAllRead() async {
    if (_unread == 0) return;
    setState(() {
      for (final i in _items) {
        i.isRead = true;
      }
    });
    try {
      await _dio.post('/api/notifications/read', data: {"all": true});
    } catch (_) {
      _toast("Could not save. Check your connection.");
      _load(showSpinner: false);
    }
  }

  Future<void> _delete({List<int>? ids}) async {
    try {
      await _dio.post(
        '/api/notifications/delete',
        data: ids == null ? {"all": true} : {"ids": ids},
      );
      if (!mounted) return;
      setState(() {
        if (ids == null) {
          _items.clear();
        } else {
          _items.removeWhere((i) => ids.contains(i.id));
        }
        _selectedIds.clear();
        _selectMode = false;
      });
    } catch (_) {
      _toast("Could not delete. Check your connection.");
    }
  }

  Future<void> _deleteOne(int id) async {
    if (await _confirm(
      "Delete Notification",
      "Are you sure you want to delete this notification?",
    )) {
      _delete(ids: [id]);
    }
  }

  Future<void> _clearAll() async {
    if (_items.isEmpty) return;
    if (await _confirm(
      "Clear All",
      "Delete all ${_items.length} notifications?",
    )) {
      _delete();
    }
  }

  // ---------- look ----------

  Color _levelColor(AppColors c, String level) {
    switch (level) {
      case "urgent":
        return Colors.redAccent;
      case "warning":
        return Colors.orange;
      default:
        return c.primary;
    }
  }

  String _badge(String level) {
    switch (level) {
      case "urgent":
        return "URGENT";
      case "warning":
        return "WARNING";
      default:
        return "";
    }
  }

  IconData _icon(NotificationItem i) {
    if (i.level == "warning" || i.level == "urgent") {
      return Icons.warning_amber_rounded;
    }
    switch (i.category) {
      case "medication":
        return Icons.medication_outlined;
      case "clinical":
        return Icons.favorite_border;
      default:
        return Icons.info_outline;
    }
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return "Just now";
    if (d.inMinutes < 60) return "${d.inMinutes}m ago";
    if (d.inHours < 24) return "${d.inHours}h ago";
    if (d.inDays < 7) return "${d.inDays}d ago";
    return "${t.day}/${t.month}/${t.year}";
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
          "Notifications",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _items.isEmpty
                ? null
                : () => setState(() {
                    _selectMode = !_selectMode;
                    _selectedIds.clear();
                  }),
            child: Text(
              _selectMode ? "Done" : "Select",
              style: TextStyle(
                color: c.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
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
            : Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => _load(showSpinner: false),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          _statusBanner(c),
                          const SizedBox(height: 14),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _filterChip(c, "all", "All (${_items.length})"),
                                const SizedBox(width: 8),
                                _filterChip(c, "medication", "Medication"),
                                const SizedBox(width: 8),
                                _filterChip(c, "clinical", "Clinical & Vitals"),
                                const SizedBox(width: 8),
                                _filterChip(c, "system", "System"),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (_filteredItems.isEmpty)
                            _emptyState(c)
                          else
                            ..._filteredItems.map(
                              (i) => _notificationCard(c, i),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_selectMode) _batchBar(c),
                ],
              ),
      ),
    );
  }

  Widget _statusBanner(AppColors c) {
    final unread = _unread;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  color: unread > 0 ? c.primary : c.onSurfaceVariant,
                  size: 10,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    unread == 0 ? "All caught up" : "$unread Unread",
                    style: TextStyle(
                      color: c.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: unread == 0 ? null : _markAllRead,
            icon: Icon(Icons.done_all, size: 16, color: c.primary),
            label: Text(
              "Mark Read",
              style: TextStyle(color: c.primary, fontSize: 11),
            ),
          ),
          TextButton.icon(
            onPressed: _items.isEmpty ? null : _clearAll,
            icon: Icon(
              Icons.delete_sweep_outlined,
              size: 16,
              color: c.onSurfaceVariant,
            ),
            label: Text(
              "Clear",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _batchBar(AppColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceContainerHighest,
        border: Border(top: BorderSide(color: c.cardBorder)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "${_selectedIds.length} selected",
            style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w600),
          ),
          ElevatedButton.icon(
            onPressed: _selectedIds.isEmpty
                ? null
                : () => _delete(ids: _selectedIds.toList()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever, size: 16),
            label: const Text("Delete Selected"),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(AppColors c, String key, String label) {
    final selected = _activeFilter == key;
    return GestureDetector(
      onTap: () => setState(() => _activeFilter = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.primary : c.surfaceContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : c.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _notificationCard(AppColors c, NotificationItem item) {
    final color = _levelColor(c, item.level);
    final badge = _badge(item.level);

    return GestureDetector(
      onTap: () {
        if (_selectMode) {
          setState(() {
            if (!_selectedIds.add(item.id)) _selectedIds.remove(item.id);
          });
        } else if (!item.isRead) {
          _markRead([item.id]);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: item.isRead
                ? Colors.transparent
                : color.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_selectMode)
              Checkbox(
                value: _selectedIds.contains(item.id),
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedIds.add(item.id);
                    } else {
                      _selectedIds.remove(item.id);
                    }
                  });
                },
              ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(_icon(item), color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (!item.isRead)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.circle, color: color, size: 8),
                        ),
                      Expanded(
                        child: Text(
                          item.title,
                          style: TextStyle(
                            color: c.onSurface,
                            fontWeight: item.isRead
                                ? FontWeight.w600
                                : FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Text(
                        _timeAgo(item.createdAt),
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  if (badge.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: color,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    item.message,
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                  ),
                  if (!_selectMode) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: "Delete",
                        onPressed: () => _deleteOne(item.id),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: c.onSurfaceVariant,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
          Icon(Icons.notifications_off_outlined, color: c.primary, size: 36),
          const SizedBox(height: 12),
          Text(
            "No notifications yet",
            style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            "Prescription scans, safety warnings and reminders will show up here.",
            textAlign: TextAlign.center,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
