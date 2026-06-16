import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/models/reminder_model.dart';

void main() {
  test('ReminderModel serializes reminder data', () {
    final reminder = ReminderModel(
      id: 'reminder-1',
      medicine: 'Paracetamol',
      time: '08:30',
      days: const ['Sen', 'Rab'],
    );

    expect(reminder.toMap(), {
      'id': 'reminder-1',
      'medicine': 'Paracetamol',
      'time': '08:30',
      'days': ['Sen', 'Rab'],
    });
  });
}
