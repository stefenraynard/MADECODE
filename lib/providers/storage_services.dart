import '../models/reminder_model.dart';

class StorageService {
  // In-memory storage untuk saat ini
  static final List<ReminderModel> _reminders = [];

  static Future<void> addReminder(ReminderModel reminder) async {
    _reminders.add(reminder);
    print('Reminder added: ${reminder.toJson()}');
    // TODO: Implement actual persistent storage (shared_preferences)
  }

  static Future<List<ReminderModel>> getReminders() async {
    return List<ReminderModel>.from(_reminders);
  }

  // Legacy single reminder support
  static Future<void> saveReminder(ReminderModel reminder) async {
    _reminders.clear();
    _reminders.add(reminder);
  }

  static Future<ReminderModel?> getReminder() async {
    if (_reminders.isEmpty) return null;
    return _reminders.first;
  }
}
