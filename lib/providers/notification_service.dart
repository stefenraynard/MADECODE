import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/reminder_model.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const int _fallAlertNotificationId = 1;
  static const int _medicineNotificationBaseId = 100000;
  static const int _medicineNotificationIdSpan = 800000;
  static const String _localTimezone = 'Asia/Jakarta';

  static final Int64List _fallVibrationPattern = Int64List.fromList([
    0,
    1000,
    500,
    1000,
    500,
    1500,
  ]);
  static final Int64List _medicineVibrationPattern = Int64List.fromList([
    0,
    600,
    250,
    600,
  ]);

  static bool _initialized = false;

  /// Inisialisasi plugin notifikasi, panggil sekali di main().
  static Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(_localTimezone));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(initSettings);

    final androidImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidImplementation?.requestNotificationsPermission();
    await androidImplementation?.requestExactAlarmsPermission();

    _initialized = true;
  }

  static Future<void> showFallAlert() async {
    await init();

    final androidDetails = AndroidNotificationDetails(
      'fall_alert_channel',
      'Fall Alert',
      channelDescription: 'Notifikasi darurat ketika jatuh terdeteksi',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'Fall Alert',
      enableVibration: true,
      vibrationPattern: _fallVibrationPattern,
      playSound: true,
      icon: '@mipmap/ic_launcher',
      color: const Color(0xFFE53935),
      styleInformation: const BigTextStyleInformation(
        'Perangkat Health Band mendeteksi kemungkinan jatuh. '
        'Segera periksa kondisi pengguna!',
        contentTitle: 'DARURAT: Jatuh terdeteksi',
        summaryText: 'Health Band Fall Alert',
      ),
      fullScreenIntent: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.critical,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(
      _fallAlertNotificationId,
      'DARURAT: Jatuh terdeteksi',
      'Segera periksa kondisi pengguna!',
      details,
    );
  }

  static Future<void> cancelFallAlert() async {
    await _plugin.cancel(_fallAlertNotificationId);
  }

  static Future<void> showMedicineReminder({
    required String medicineName,
    required String time,
  }) async {
    await init();

    final androidDetails = AndroidNotificationDetails(
      'medicine_reminder_channel',
      'Reminder Obat',
      channelDescription: 'Pengingat waktu minum obat',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      vibrationPattern: _medicineVibrationPattern,
      playSound: true,
      icon: '@mipmap/ic_launcher',
      color: const Color(0xFF2196F3),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(
      2,
      'Waktunya minum obat',
      '$medicineName - $time',
      details,
    );
  }

  /// Sinkronkan semua reminder Firebase ke jadwal notifikasi lokal.
  static Future<void> syncMedicineReminders(
    List<ReminderModel> reminders,
  ) async {
    await init();
    await _cancelScheduledMedicineReminders();

    for (final reminder in reminders) {
      await _scheduleMedicineReminder(reminder);
    }
  }

  static Future<void> _scheduleMedicineReminder(ReminderModel reminder) async {
    final parsedTime = _parseReminderTime(reminder.time);
    if (parsedTime == null || reminder.medicine.trim().isEmpty) return;

    final weekdays =
        reminder.days.map(_weekdayFromLabel).whereType<int>().toSet().toList()
          ..sort();

    if (weekdays.isEmpty) {
      await _zonedScheduleMedicineNotification(
        reminder: reminder,
        discriminator: 'daily',
        scheduledDate: _nextInstanceOfTime(parsedTime[0], parsedTime[1]),
        matchComponents: DateTimeComponents.time,
      );
      return;
    }

    for (final weekday in weekdays) {
      await _zonedScheduleMedicineNotification(
        reminder: reminder,
        discriminator: 'weekday-$weekday',
        scheduledDate: _nextInstanceOfWeekday(
          weekday,
          parsedTime[0],
          parsedTime[1],
        ),
        matchComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  static Future<void> _zonedScheduleMedicineNotification({
    required ReminderModel reminder,
    required String discriminator,
    required tz.TZDateTime scheduledDate,
    required DateTimeComponents matchComponents,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'medicine_reminder_channel',
        'Reminder Obat',
        channelDescription: 'Pengingat waktu minum obat',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        vibrationPattern: _medicineVibrationPattern,
        playSound: true,
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF2196F3),
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final id = _medicineNotificationIdFor(reminder, discriminator);

    try {
      await _plugin.zonedSchedule(
        id,
        'Waktunya minum obat',
        '${reminder.medicine} - ${reminder.time}',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchComponents,
        payload: 'medicine:${reminder.id}',
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id,
        'Waktunya minum obat',
        '${reminder.medicine} - ${reminder.time}',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchComponents,
        payload: 'medicine:${reminder.id}',
      );
    }
  }

  static Future<void> _cancelScheduledMedicineReminders() async {
    final pendingRequests = await _plugin.pendingNotificationRequests();

    for (final request in pendingRequests) {
      if (_isMedicineNotificationId(request.id)) {
        await _plugin.cancel(request.id);
      }
    }
  }

  static List<int>? _parseReminderTime(String time) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time.trim());
    if (match == null) return null;

    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);

    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;

    return [hour, minute];
  }

  static tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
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

    return scheduledDate;
  }

  static tz.TZDateTime _nextInstanceOfWeekday(
    int weekday,
    int hour,
    int minute,
  ) {
    var scheduledDate = _nextInstanceOfTime(hour, minute);

    while (scheduledDate.weekday != weekday) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    return scheduledDate;
  }

  static int? _weekdayFromLabel(String label) {
    switch (label.trim().toLowerCase()) {
      case 'sen':
        return DateTime.monday;
      case 'sel':
        return DateTime.tuesday;
      case 'rab':
        return DateTime.wednesday;
      case 'kam':
        return DateTime.thursday;
      case 'jum':
        return DateTime.friday;
      case 'sab':
        return DateTime.saturday;
      case 'min':
        return DateTime.sunday;
      default:
        return null;
    }
  }

  static int _medicineNotificationIdFor(
    ReminderModel reminder,
    String discriminator,
  ) {
    final key = [
      reminder.id,
      reminder.medicine,
      reminder.time,
      reminder.days.join(','),
      discriminator,
    ].join('|');

    return _medicineNotificationBaseId +
        (_stableHash(key) % _medicineNotificationIdSpan);
  }

  static bool _isMedicineNotificationId(int id) {
    return id >= _medicineNotificationBaseId &&
        id < _medicineNotificationBaseId + _medicineNotificationIdSpan;
  }

  static int _stableHash(String value) {
    var hash = 0x811c9dc5;

    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }

    return hash;
  }
}
