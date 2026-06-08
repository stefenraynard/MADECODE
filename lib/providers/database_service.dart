import 'dart:async';
import 'package:firebase_database/firebase_database.dart';
import '../models/reminder_model.dart';
import 'auth_service.dart';

class DatabaseService {
  static final FirebaseDatabase _db = FirebaseDatabase.instance;

  // ─── Sensor Data (IoT Jam Tangan) ──────────────────────────────────────────

  /// Stream data sensor real-time dari jam tangan
  /// Path: /sensor_data/
  static Stream<Map<String, dynamic>> get sensorStream {
    return _db.ref('sensor_data').onValue.map((event) {
      if (event.snapshot.value == null) {
        return {'bpm': 0, 'spo2': 0, 'fall': false};
      }
      final data = Map<String, dynamic>.from(
        event.snapshot.value as Map,
      );
      return {
        'bpm': (data['bpm'] ?? 0) is int
            ? data['bpm']
            : (data['bpm'] as num?)?.toInt() ?? 0,
        'spo2': (data['spo2'] ?? 0) is int
            ? data['spo2']
            : (data['spo2'] as num?)?.toInt() ?? 0,
        'fall': data['fall'] ?? false,
      };
    });
  }

  // ─── Riwayat Sensor ────────────────────────────────────────────────────────

  /// Ambil riwayat data sensor (history)
  /// Path: /history/
  static Stream<List<Map<String, dynamic>>> get historyStream {
    return _db.ref('history').onValue.map((event) {
      if (event.snapshot.value == null) return [];

      final raw = event.snapshot.value as Map;
      final List<Map<String, dynamic>> list = [];

      raw.forEach((key, value) {
        if (value is Map) {
          list.add({
            'key': key,
            'bpm': (value['bpm'] as num?)?.toInt() ?? 0,
            'spo2': (value['spo2'] as num?)?.toInt() ?? 0,
            'fall': value['fall'] ?? false,
            'timestamp': value['timestamp'] ?? '',
          });
        }
      });

      // Sort by timestamp descending
      list.sort((a, b) =>
          b['timestamp'].toString().compareTo(a['timestamp'].toString()));

      return list;
    });
  }

  // ─── Reminder per-User ─────────────────────────────────────────────────────

  /// Path reminder user: /users/{uid}/reminders/
  static DatabaseReference _remindersRef() {
    final uid = AuthService.currentUid;
    if (uid == null) throw Exception('User belum login');
    return _db.ref('users/$uid/reminders');
  }

  /// Stream daftar reminder user yang sedang login
  static Stream<List<ReminderModel>> get remindersStream {
    return _remindersRef().onValue.map((event) {
      if (event.snapshot.value == null) return [];

      final raw = event.snapshot.value as Map;
      final List<ReminderModel> list = [];

      raw.forEach((key, value) {
        if (value is Map) {
          try {
            list.add(ReminderModel(
              id: key.toString(),
              medicine: value['medicine'] ?? '',
              time: value['time'] ?? '',
              days: value['days'] != null
                  ? List<String>.from(value['days'])
                  : [],
            ));
          } catch (_) {}
        }
      });

      return list;
    });
  }

  /// Tambah reminder baru
  static Future<void> addReminder(ReminderModel reminder) async {
    final ref = _remindersRef().push();
    await ref.set({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  /// Hapus reminder berdasarkan ID
  static Future<void> deleteReminder(String id) async {
    await _remindersRef().child(id).remove();
  }

  /// Update reminder
  static Future<void> updateReminder(ReminderModel reminder) async {
    await _remindersRef().child(reminder.id).update({
      'medicine': reminder.medicine,
      'time': reminder.time,
      'days': reminder.days,
    });
  }
}
