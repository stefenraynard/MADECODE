// storage_services.dart - Tidak lagi digunakan secara aktif.
// Semua operasi reminder sekarang menggunakan DatabaseService (Firebase RTDB).
// File ini dipertahankan agar tidak ada breaking import dari kode lama.

import '../models/reminder_model.dart';

class StorageService {
  static final List<ReminderModel> _reminders = [];

  static Future<void> addReminder(ReminderModel reminder) async {
    _reminders.add(reminder);
  }

  static Future<List<ReminderModel>> getReminders() async {
    return List<ReminderModel>.from(_reminders);
  }

  static Future<void> saveReminder(ReminderModel reminder) async {
    _reminders.clear();
    _reminders.add(reminder);
  }

  static Future<ReminderModel?> getReminder() async {
    if (_reminders.isEmpty) return null;
    return _reminders.first;
  }
}
