import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/reminder_model.dart';
import 'auth_service.dart';

class DatabaseService {
  static final FirebaseDatabase _db = FirebaseDatabase.instance;

  static Stream<List<String>> get pairedDevicesStream {
    final uid = AuthService.currentUid;
    if (uid == null) return Stream.value([]);
    return _db.ref('users/$uid/devices').onValue.map((event) {
      if (event.snapshot.value == null || event.snapshot.value is! Map) return [];
      final raw = event.snapshot.value as Map;
      return raw.keys.map((key) => key.toString()).toList();
    });
  }

  static Future<bool> pairDevice(String code) async {
    final uid = AuthService.currentUid;
    if (uid == null) return false;

    final upperCode = code.trim().toUpperCase();
    final snapshot = await _db.ref('devices').get();
    if (!snapshot.exists || snapshot.value == null) return false;

    final devices = snapshot.value as Map;
    String? matchedDeviceId;

    for (final entry in devices.entries) {
      final deviceId = entry.key.toString();
      final val = entry.value;
      if (val is Map) {
        final pairingCode = val['pairingCode']?.toString().toUpperCase();
        if (pairingCode == upperCode || deviceId.toUpperCase().endsWith(upperCode)) {
          final owner = val['ownerUID']?.toString();
          if (owner == null || owner.isEmpty || owner == 'null' || owner == uid) {
            matchedDeviceId = deviceId;
            break;
          }
        }
      }
    }

    if (matchedDeviceId != null) {
      await _db.ref('devices/$matchedDeviceId/ownerUID').set(uid);
      await _db.ref('users/$uid/devices/$matchedDeviceId').set(true);
      return true;
    }

    return false;
  }

  static Future<void> unpairDevice(String deviceId) async {
    final uid = AuthService.currentUid;
    if (uid == null) return;
    await _db.ref('devices/$deviceId/ownerUID').set('null');
    await _db.ref('users/$uid/devices/$deviceId').remove();
  }

  /// Stream data sensor real-time dari jam tangan.
  static Stream<Map<String, dynamic>> sensorStream(String deviceId) {
    late StreamController<Map<String, dynamic>> controller;
    StreamSubscription<DatabaseEvent>? sensorSubscription;
    StreamSubscription<DatabaseEvent>? overrideSubscription;

    var sensorData = _emptySensorData();
    bool? fallOverride;

    void emit() {
      if (controller.isClosed) return;

      final isFall = sensorData['fall'] == true ? true : (fallOverride ?? false);

      controller.add({
        ...sensorData,
        'fall': isFall,
      });
    }

    controller = StreamController<Map<String, dynamic>>.broadcast(
      onListen: () {
        final uid = AuthService.currentUid ?? 'anonymous';
        sensorSubscription = _db
            .ref('users/$uid/devices_data/$deviceId/sensor_data')
            .onValue
            .listen((event) {
          sensorData = _parseSensorSnapshot(event.snapshot.value);
          emit();
        });

        overrideSubscription = _db
            .ref('users/$uid/devices_data/$deviceId/overrides/fall')
            .onValue
            .listen((event) {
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

  /// Path yang dibaca jam untuk override fall.
  static Future<void> setFallOverride(String deviceId, bool detected) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final uid = AuthService.currentUid ?? 'anonymous';
    final basePath = 'users/$uid/devices_data/$deviceId';

    await _db.ref().update({
      '$basePath/overrides/fall/enabled': true,
      '$basePath/overrides/fall/value': detected,
      '$basePath/overrides/fall/updatedAt': ServerValue.timestamp,
      '$basePath/overrides/fall/updatedBy': uid,
      '$basePath/overrides/fall/nonce': now,
      '$basePath/sensor_data/fall': detected,
      '$basePath/sensor_data/override': true,
      '$basePath/sensor_data/updatedAt': ServerValue.timestamp,
      '$basePath/watch_commands/fall_alert/active': detected,
      '$basePath/watch_commands/fall_alert/type': 'fall_alert',
      '$basePath/watch_commands/fall_alert/detected': detected,
      '$basePath/watch_commands/fall_alert/message':
          detected ? 'Jatuh terdeteksi' : 'Status aman',
      '$basePath/watch_commands/fall_alert/updatedAt': ServerValue.timestamp,
      '$basePath/watch_commands/fall_alert/updatedBy': uid,
      '$basePath/watch_commands/fall_alert/nonce': now,
    });
  }

  /// Ambil riwayat data sensor.
  static Stream<List<Map<String, dynamic>>> historyStream(String deviceId) {
    final uid = AuthService.currentUid ?? 'anonymous';
    final path = 'users/$uid/devices_data/$deviceId/history';
    debugPrint('[HistoryStream] Listening path: $path');
    return _db
        .ref(path)
        .onValue
        .map((event) {
      if (event.snapshot.value == null) {
        debugPrint('[HistoryStream] Data kosong di path: $path');
        return [];
      }

      final raw = event.snapshot.value as Map;
      debugPrint('[HistoryStream] Ditemukan ${raw.length} entries di path: $path');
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

      debugPrint('[HistoryStream] Parsed ${list.length} valid entries');
      return list;
    });
  }

  /// Simpan snapshot data sensor ke riwayat (history).
  static Future<void> saveHistory(
    String deviceId, {
    required int bpm,
    required int spo2,
    required bool fall,
  }) async {
    final uid = AuthService.currentUid;
    if (uid == null) return;

    // Jangan simpan jika data belum valid
    if (bpm <= 0 && spo2 <= 0) return;

    final historyRef = _db.ref('users/$uid/devices_data/$deviceId/history');
    final ref = historyRef.push();
    await ref.set({
      'bpm': bpm,
      'spo2': spo2,
      'fall': fall,
      'timestamp': DateTime.now().toIso8601String(),
    });

    // Bersihkan data riwayat yang lebih dari 24 jam
    try {
      final now = DateTime.now();
      final cutoff = now.subtract(const Duration(hours: 24));
      final snapshot = await historyRef.get();
      if (snapshot.exists && snapshot.value is Map) {
        final data = snapshot.value as Map;
        final updates = <String, Object?>{};
        data.forEach((key, val) {
          if (val is Map) {
            final tsStr = val['timestamp']?.toString();
            if (tsStr != null) {
              try {
                final ts = DateTime.parse(tsStr);
                if (ts.isBefore(cutoff)) {
                  updates[key] = null;
                }
              } catch (_) {}
            }
          }
        });
        if (updates.isNotEmpty) {
          await historyRef.update(updates);
          debugPrint('[History Cleanup] Berhasil menghapus ${updates.length} entri lama (>24 jam)');
        }
      }
    } catch (e) {
      debugPrint('[History Cleanup] Error: $e');
    }
  }

  static DatabaseReference _remindersRef(String deviceId) {
    final uid = AuthService.currentUid;
    if (uid == null) throw Exception('User belum login');
    return _db.ref('users/$uid/devices_data/$deviceId/reminders');
  }

  /// Stream daftar reminder user yang sedang login.
  static Stream<List<ReminderModel>> remindersStream(String deviceId) {
    return _remindersRef(deviceId).onValue.map((event) {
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
    String deviceId,
    List<ReminderModel> reminders,
  ) async {
    final uid = AuthService.currentUid ?? 'anonymous';
    final basePath = 'users/$uid/devices_data/$deviceId';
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
        .ref('$basePath/overrides/medicine_reminder/schedule')
        .set(schedule.isEmpty ? null : schedule);

    await _db.ref('$basePath/overrides/medicine_reminder').update({
      'enabled': reminders.isNotEmpty,
      'updatedAt': ServerValue.timestamp,
      'updatedBy': uid,
    });
  }

  /// Kirim perintah reminder obat aktif ke Firebase untuk dibaca jam.
  static Future<void> triggerMedicineReminderOverride(
    String deviceId,
    ReminderModel reminder, {
    String source = 'app',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final uid = AuthService.currentUid ?? 'anonymous';
    final basePath = 'users/$uid/devices_data/$deviceId';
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
      updates['$basePath/overrides/medicine_reminder/active/$key'] = value;
      updates['$basePath/watch_commands/medicine_reminder/$key'] = value;
    });

    await _db.ref().update(updates);
  }

  /// Tambah reminder baru.
  static Future<void> addReminder(String deviceId, ReminderModel reminder) async {
    final ref = _remindersRef(deviceId).push();
    await ref.set({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  /// Hapus reminder berdasarkan ID.
  static Future<void> deleteReminder(String deviceId, String id) async {
    await _remindersRef(deviceId).child(id).remove();
  }

  /// Update reminder.
  static Future<void> updateReminder(String deviceId, ReminderModel reminder) async {
    await _remindersRef(deviceId).child(reminder.id).update({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
    });
  }

  static Map<String, dynamic> _emptySensorData() {
    return {
      'bpm': 0,
      'spo2': 0,
      'fall': false,
      'accel_x': 0.0,
      'accel_y': 0.0,
      'accel_z': 0.0,
      'accel_magnitude': 1.0,
      'gyro_x': 0.0,
      'gyro_y': 0.0,
      'gyro_z': 0.0,
    };
  }

  static Map<String, dynamic> _parseSensorSnapshot(Object? value) {
    if (value is! Map) return _emptySensorData();

    return {
      'bpm': _toInt(value['bpm']),
      'spo2': _toInt(value['spo2']),
      'fall': _toBool(value['fall'] ?? value['fall_detected']),
      'accel_x': _toDouble(value['accel_x']),
      'accel_y': _toDouble(value['accel_y']),
      'accel_z': _toDouble(value['accel_z']),
      'accel_magnitude': _toDouble(value['accel_magnitude']),
      'gyro_x': _toDouble(value['gyro_x']),
      'gyro_y': _toDouble(value['gyro_y']),
      'gyro_z': _toDouble(value['gyro_z']),
      'updatedAt': value['updatedAt'],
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

  static double _toDouble(Object? value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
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
