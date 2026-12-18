import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Opt-in daily study reminder. Off by default; the user turns it on in
/// Settings. Scheduled on device only, no server involved.
class Reminders {
  Reminders._();

  static const _kOn = 'reminder_on';
  static const _kMinutes = 'reminder_minutes';
  static const _id = 7001;
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool isOn(SharedPreferences p) {
    try {
      return p.getBool(_kOn) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Minutes after midnight, local time. Default 19:00.
  static int minutes(SharedPreferences p) {
    try {
      return p.getInt(_kMinutes) ?? 19 * 60;
    } catch (_) {
      return 19 * 60;
    }
  }

  static Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Asks for notification permission (Android 13+, iOS). True if allowed.
  static Future<bool> _permission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  /// Turns the reminder on at [minutes] after midnight. Returns false when
  /// the user denied notification permission (nothing is scheduled then).
  static Future<bool> enable(
    SharedPreferences prefs,
    int minutes, {
    required String title,
    required String body,
  }) async {
    if (!supported) return false;
    await _init();
    if (!await _permission()) return false;
    await prefs.setBool(_kOn, true);
    await prefs.setInt(_kMinutes, minutes);
    await prefs.setString('reminder_title', title);
    await prefs.setString('reminder_body', body);
    await _schedule(minutes, title, body);
    return true;
  }

  static Future<void> disable(SharedPreferences prefs) async {
    await prefs.setBool(_kOn, false);
    if (!supported) return;
    await _init();
    await _plugin.cancel(id: _id);
  }

  /// Call on app start: re-applies the schedule so it follows time-zone and
  /// daylight-saving changes.
  static Future<void> refresh(SharedPreferences prefs) async {
    if (!supported || !isOn(prefs)) return;
    await _init();
    await _schedule(
      minutes(prefs),
      prefs.getString('reminder_title') ?? 'PMP Prep',
      prefs.getString('reminder_body') ?? '',
    );
  }

  static Future<void> _schedule(int minutes, String title, String body) async {
    // Next local HH:mm, expressed as the same instant in UTC. The daily
    // repeat then keeps that instant; refresh() on each launch corrects it.
    final now = DateTime.now();
    var at = DateTime(
      now.year,
      now.month,
      now.day,
      minutes ~/ 60,
      minutes % 60,
    );
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    final when = tz.TZDateTime.from(at.toUtc(), tz.UTC);
    await _plugin.zonedSchedule(
      id: _id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'study_reminder',
          'Study reminder',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
