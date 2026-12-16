import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static int _nextId = 0;

  static const AndroidNotificationDetails _vibrateDetails =
      AndroidNotificationDetails(
        'pharmadex_expiry_channel',
        'Pengingat Kedaluwarsa & Stok',
        channelDescription:
            'Notifikasi pengingat stok obat yang hampir atau sudah kedaluwarsa',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
      );

  static const AndroidNotificationDetails _silentVibrationDetails =
      AndroidNotificationDetails(
        'pharmadex_expiry_silent_channel',
        'Pengingat Kedaluwarsa (Tanpa Getar)',
        channelDescription:
            'Notifikasi pengingat stok obat tanpa getaran',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: false,
      );

  static NotificationDetails _details({required bool enableVibration}) =>
      NotificationDetails(
        android: enableVibration ? _vibrateDetails : _silentVibrationDetails,
      );

  static Future<void> init() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    await _plugin.initialize(
      settings: const InitializationSettings(android: androidSettings),
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        debugPrint('Notifikasi ditekan, payload: ${response.payload}');
      },
    );
  }

  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  static Future<void> show({
    required String title,
    required String body,
    String? payload,
    bool enableVibration = true,
  }) async {
    await _plugin.show(
      id: _nextId++,
      title: title,
      body: body,
      notificationDetails: _details(enableVibration: enableVibration),
      payload: payload,
    );
  }

  static Future<bool> scheduleReminder({
    required String id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String payload = 'expiry_reminder',
    bool enableVibration = true,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (!scheduledDate.isAfter(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    final exact = await _ensureExactAlarmPermission();

    await _plugin.zonedSchedule(
      id: _reminderId(id),
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: _details(enableVibration: enableVibration),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );

    return exact;
  }

  /// Menghitung waktu pengingat berikutnya berdasarkan interval menit dari pukul 00:00.
  static DateTime nextIntervalOccurrence(int intervalMinutes, {DateTime? from}) {
    final safeInterval = intervalMinutes <= 0 ? 60 : intervalMinutes;
    final now = from ?? DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final minutesSinceMidnight = now.difference(startOfDay).inMinutes;
    final nextSlot = ((minutesSinceMidnight ~/ safeInterval) + 1) * safeInterval;
    return startOfDay.add(Duration(minutes: nextSlot));
  }

  static Future<void> cancelReminder(String id) async {
    await _plugin.cancel(id: _reminderId(id));
  }

  static Future<bool> _ensureExactAlarmPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;

    final alreadyAllowed =
        await android.canScheduleExactNotifications() ?? false;
    if (alreadyAllowed) return true;

    return await android.requestExactAlarmsPermission() ?? false;
  }

  static int _reminderId(String id) {
    var hash = 0;
    for (final code in id.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return hash;
  }
}
