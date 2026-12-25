import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'api_service.dart';

/// Phone alerts for reminders. They fire at the set time even when the app is closed.
///
/// Call ReminderAlarms.instance.sync(reminders) whenever the reminder list is
/// loaded or changed. It clears every scheduled alert and sets them up again
/// from the list, so it never creates duplicates.
///
/// What it follows from Notifications & Alerts settings:
///   pill_reminders (tablets), refill_reminder (refills) and
///   appointment_reminders (24h, 1h, 15m before a doctor visit).
class ReminderAlarms {
  ReminderAlarms._();
  static final ReminderAlarms instance = ReminderAlarms._();

  static const _waterKey = 'water_reminder';
  static const _waterFirstHour = 8; // 8 AM
  static const _waterLastHour = 20; // 8 PM

  final _plugin = FlutterLocalNotificationsPlugin();
  final _storage = const FlutterSecureStorage();
  bool _ready = false;

  static const _reminderDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Medicine, refill and appointment reminders',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static const _waterDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'water',
      'Water reminders',
      channelDescription: 'Reminders to drink water',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<bool> _init() async {
    if (_ready) return true;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _android?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  Future<AndroidScheduleMode> _mode() async {
    try {
      if (await _android?.canScheduleExactNotifications() == true) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  // The phone's clock time is turned into the same moment in UTC. Alerts then
  // fire at the right local time without needing a time zone lookup.
  tz.TZDateTime _at(DateTime local) => tz.TZDateTime.from(local, tz.UTC);

  // ---------- water reminder setting (kept on this phone) ----------

  Future<({bool on, int every})> loadWater() async {
    try {
      final raw = await _storage.read(key: _waterKey);
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        return (on: m['on'] == true, every: (m['every'] as num?)?.toInt() ?? 2);
      }
    } catch (_) {}
    return (on: false, every: 2);
  }

  Future<void> saveWater({required bool on, required int every}) async {
    try {
      await _storage.write(
        key: _waterKey,
        value: jsonEncode({'on': on, 'every': every}),
      );
    } catch (_) {}
  }

  // ---------- scheduling ----------

  Future<void> sync(List<Map<String, dynamic>> reminders) async {
    if (!await _init()) return;
    try {
      final prefs = await _alertSettings();
      final mode = await _mode();
      final now = DateTime.now();

      await _plugin.cancelAll();

      for (final r in reminders) {
        await _scheduleReminder(r, prefs, mode, now);
      }
      await _scheduleWater(mode, now);
    } catch (_) {
      // Alerts are a bonus. A failure here must never break the screen.
    }
  }

  Future<Map<String, dynamic>> _alertSettings() async {
    try {
      final res = await ApiService().dio.get('/api/settings/notifications');
      return Map<String, dynamic>.from(res.data['settings']);
    } catch (_) {
      return {};
    }
  }

  Future<void> _scheduleReminder(
    Map<String, dynamic> r,
    Map<String, dynamic> prefs,
    AndroidScheduleMode mode,
    DateTime now,
  ) async {
    final id = r['id'] as int;
    final name = (r['medicine_name'] ?? '').toString();
    final kind = (r['kind'] ?? 'tablet').toString();
    final time = _parseTime(r['dose_time']);
    if (time == null) return;
    final date = _parseDate(r['dose_date']);
    final done = r['taken'] == true;
    final slot = (r['slot'] ?? '').toString();
    final tabletBody = slot.isEmpty ? name : '$name, $slot dose';

    // The id leaves room for several alerts per reminder.
    int alertId(int n) => id * 10 + n;

    if (kind == 'tablet') {
      if (prefs['pill_reminders'] == false) return;
      if (date == null) {
        // Every day. If it is already taken today, start tomorrow.
        var first = DateTime(now.year, now.month, now.day, time.$1, time.$2);
        if (!first.isAfter(now) || done) {
          first = first.add(const Duration(days: 1));
        }
        await _schedule(
          alertId(0),
          'Time for your medicine',
          tabletBody,
          first,
          _reminderDetails,
          mode,
          daily: true,
        );
      } else if (!done) {
        await _schedule(
          alertId(0),
          'Time for your medicine',
          tabletBody,
          DateTime(date.$1, date.$2, date.$3, time.$1, time.$2),
          _reminderDetails,
          mode,
        );
      }
      return;
    }

    if (done || date == null) return;
    final when = DateTime(date.$1, date.$2, date.$3, time.$1, time.$2);

    if (kind == 'refill') {
      if (prefs['refill_reminder'] == false) return;
      await _schedule(
        alertId(0),
        'Refill reminder',
        'Time to refill $name.',
        when,
        _reminderDetails,
        mode,
      );
    } else if (kind == 'appointment') {
      await _schedule(
        alertId(0),
        'Appointment now',
        name,
        when,
        _reminderDetails,
        mode,
      );
      final offsets = (prefs['appointment_reminders'] as List?) ?? const [];
      const lengths = {
        '24h': Duration(hours: 24),
        '1h': Duration(hours: 1),
        '15m': Duration(minutes: 15),
      };
      const words = {
        '24h': 'tomorrow',
        '1h': 'in 1 hour',
        '15m': 'in 15 minutes',
      };
      var n = 1;
      for (final o in offsets) {
        final len = lengths[o];
        if (len == null) continue;
        await _schedule(
          alertId(n++),
          'Upcoming appointment',
          '$name ${words[o]}.',
          when.subtract(len),
          _reminderDetails,
          mode,
        );
      }
    } else {
      await _schedule(
        alertId(0),
        'Reminder',
        name,
        when,
        _reminderDetails,
        mode,
      );
    }
  }

  Future<void> _scheduleWater(AndroidScheduleMode mode, DateTime now) async {
    final w = await loadWater();
    if (!w.on) return;
    var n = 0;
    for (var h = _waterFirstHour; h <= _waterLastHour; h += w.every) {
      var first = DateTime(now.year, now.month, now.day, h, 0);
      if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
      await _schedule(
        900000 + n++,
        'Water reminder',
        'Time to drink a glass of water.',
        first,
        _waterDetails,
        mode,
        daily: true,
      );
    }
  }

  Future<void> _schedule(
    int id,
    String title,
    String body,
    DateTime when,
    NotificationDetails details,
    AndroidScheduleMode mode, {
    bool daily = false,
  }) async {
    if (!daily && !when.isAfter(DateTime.now())) return; // already past
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: _at(when),
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: daily ? DateTimeComponents.time : null,
    );
  }

  /// Shows an alert right now. Used by the Test alert button to check that the
  /// phone allows notifications.
  Future<bool> showTest() async {
    if (!await _init()) return false;
    try {
      await _plugin.show(
        id: 999999,
        title: 'Smart Care test alert',
        body: 'Reminder alerts are working on this phone.',
        notificationDetails: _reminderDetails,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- small helpers ----------

  (int, int)? _parseTime(dynamic t) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch((t ?? '').toString());
    if (m == null) return null;
    return (int.parse(m.group(1)!), int.parse(m.group(2)!));
  }

  (int, int, int)? _parseDate(dynamic d) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
        .firstMatch((d ?? '').toString());
    if (m == null) return null;
    return (
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
}
