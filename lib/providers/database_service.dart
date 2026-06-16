import 'dart:async';

import 'package:firebase_database/firebase_database.dart';

import '../models/reminder_model.dart';
import 'auth_service.dart';

class DatabaseService {
  static final FirebaseDatabase _db = FirebaseDatabase.instance;

  /// Stream data sensor real-time dari jam tangan.
  ///
  /// Data asli tetap di /sensor_data, tetapi /overrides/fall bisa memaksa
  /// status fall untuk kebutuhan demo atau kendali dari Firebase Console.
  static Stream<Map<String, dynamic>> get sensorStream {
    late StreamController<Map<String, dynamic>> controller;
    StreamSubscription<DatabaseEvent>? sensorSubscription;
    StreamSubscription<DatabaseEvent>? overrideSubscription;

    var sensorData = _emptySensorData();
    bool? fallOverride;

    void emit() {
      if (controller.isClosed) return;

      controller.add({
        ...sensorData,
        'fall': fallOverride ?? sensorData['fall'] ?? false,
      });
    }

    controller = StreamController<Map<String, dynamic>>.broadcast(
      onListen: () {
        sensorSubscription = _db.ref('sensor_data').onValue.listen((event) {
          sensorData = _parseSensorSnapshot(event.snapshot.value);
          emit();
        });

        overrideSubscription = _db.ref('overrides/fall').onValue.listen((
          event,
        ) {
          fallOverride = _parseFallOverride(event.snapshot.value);
          emit();
        });
      },
      onCancel: () async {
        await sensorSubscription?.cancel();
        await overrideSubscription?.cancel();
      },
    );

    return controller.stream;
  }

  /// Path yang dibaca jam untuk override fall:
  /// /overrides/fall dan /watch_commands/fall_alert.
  static Future<void> setFallOverride(bool detected) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final uid = AuthService.currentUid ?? 'anonymous';

    await _db.ref().update({
      'overrides/fall/enabled': true,
      'overrides/fall/value': detected,
      'overrides/fall/updatedAt': ServerValue.timestamp,
      'overrides/fall/updatedBy': uid,
      'overrides/fall/nonce': now,
      'sensor_data/fall': detected,
      'sensor_data/override': true,
      'sensor_data/updatedAt': ServerValue.timestamp,
      'watch_commands/fall_alert/active': detected,
      'watch_commands/fall_alert/type': 'fall_alert',
      'watch_commands/fall_alert/detected': detected,
      'watch_commands/fall_alert/message': detected
          ? 'Jatuh terdeteksi'
          : 'Status aman',
      'watch_commands/fall_alert/updatedAt': ServerValue.timestamp,
      'watch_commands/fall_alert/updatedBy': uid,
      'watch_commands/fall_alert/nonce': now,
    });
  }

  /// Ambil riwayat data sensor dari /history.
  static Stream<List<Map<String, dynamic>>> get historyStream {
    return _db.ref('history').onValue.map((event) {
      if (event.snapshot.value == null) return [];

      final raw = event.snapshot.value as Map;
      final list = <Map<String, dynamic>>[];

      raw.forEach((key, value) {
        if (value is Map) {
          list.add({
            'key': key,
            'bpm': _toInt(value['bpm']),
            'spo2': _toInt(value['spo2']),
            'fall': _toBool(value['fall']),
            'timestamp': value['timestamp'] ?? '',
          });
        }
      });

      list.sort(
        (a, b) =>
            b['timestamp'].toString().compareTo(a['timestamp'].toString()),
      );

      return list;
    });
  }

  static DatabaseReference _remindersRef() {
    final uid = AuthService.currentUid;
    if (uid == null) throw Exception('User belum login');
    return _db.ref('users/$uid/reminders');
  }

  /// Stream daftar reminder user yang sedang login.
  static Stream<List<ReminderModel>> get remindersStream {
    return _remindersRef().onValue.map((event) {
      if (event.snapshot.value == null) return [];

      final raw = event.snapshot.value as Map;
      final list = <ReminderModel>[];

      raw.forEach((key, value) {
        if (value is Map) {
          try {
            list.add(
              ReminderModel(
                id: key.toString(),
                medicine: value['medicine']?.toString() ?? '',
                time: value['time']?.toString() ?? '',
                days: _parseDays(value['days']),
              ),
            );
          } catch (_) {}
        }
      });

      return list;
    });
  }

  /// Mirror jadwal reminder ke Firebase supaya jam bisa membaca jadwal obat.
  static Future<void> syncMedicineScheduleForWatch(
    List<ReminderModel> reminders,
  ) async {
    final uid = AuthService.currentUid ?? 'anonymous';
    final schedule = <String, dynamic>{};

    for (var i = 0; i < reminders.length; i++) {
      final reminder = reminders[i];
      final key = _safeFirebaseKey(
        reminder.id.isNotEmpty ? reminder.id : 'local-$i',
      );

      schedule[key] = {
        'id': reminder.id,
        'medicine': reminder.medicine,
        'time': reminder.time,
        'days': reminder.days,
        'enabled': true,
      };
    }

    await _db
        .ref('overrides/medicine_reminder/schedule')
        .set(schedule.isEmpty ? null : schedule);

    await _db.ref('overrides/medicine_reminder').update({
      'enabled': reminders.isNotEmpty,
      'updatedAt': ServerValue.timestamp,
      'updatedBy': uid,
    });
  }

  /// Kirim perintah reminder obat aktif ke Firebase untuk dibaca jam.
  static Future<void> triggerMedicineReminderOverride(
    ReminderModel reminder, {
    String source = 'app',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final uid = AuthService.currentUid ?? 'anonymous';
    final activePayload = {
      'active': true,
      'type': 'medicine_reminder',
      'id': reminder.id,
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
      'message': 'Waktunya minum ${reminder.medicine}',
      'source': source,
      'triggeredAt': ServerValue.timestamp,
      'updatedBy': uid,
      'nonce': now,
    };

    final updates = <String, Object?>{};

    activePayload.forEach((key, value) {
      updates['overrides/medicine_reminder/active/$key'] = value;
      updates['watch_commands/medicine_reminder/$key'] = value;
    });

    await _db.ref().update(updates);
  }

  /// Tambah reminder baru.
  static Future<void> addReminder(ReminderModel reminder) async {
    final ref = _remindersRef().push();
    await ref.set({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  /// Hapus reminder berdasarkan ID.
  static Future<void> deleteReminder(String id) async {
    await _remindersRef().child(id).remove();
  }

  /// Update reminder.
  static Future<void> updateReminder(ReminderModel reminder) async {
    await _remindersRef().child(reminder.id).update({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
    });
  }

  static Map<String, dynamic> _emptySensorData() {
    return {'bpm': 0, 'spo2': 0, 'fall': false};
  }

  static Map<String, dynamic> _parseSensorSnapshot(Object? value) {
    if (value is! Map) return _emptySensorData();

    return {
      'bpm': _toInt(value['bpm']),
      'spo2': _toInt(value['spo2']),
      'fall': _toBool(value['fall']),
    };
  }

  static bool? _parseFallOverride(Object? value) {
    if (value == null) return null;

    if (value is Map) {
      final enabled = _toBool(value['enabled']);
      if (!enabled) return null;

      return _toBool(value['value'] ?? value['fall'] ?? value['detected']);
    }

    return _toBool(value);
  }

  static int _toInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static bool _toBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' || normalized == '1' || normalized == 'yes';
    }
    return false;
  }

  static List<String> _parseDays(Object? value) {
    if (value is List) {
      return value.map((day) => day.toString()).toList();
    }

    if (value is Map) {
      return value.values.map((day) => day.toString()).toList();
    }

    return [];
  }

  static String _safeFirebaseKey(String value) {
    return value.replaceAll(RegExp(r'[.#$/\[\]]'), '_');
  }
}
