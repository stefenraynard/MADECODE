import 'dart:convert';

class ReminderModel {
  String medicine;
  String time;
  List<String> days;

  ReminderModel({
    required this.medicine,
    required this.time,
    required this.days,
  });

  Map<String, dynamic> toMap() {
    return {
      'medicine': medicine,
      'time': time,
      'days': days,
    };
  }

  factory ReminderModel.fromMap(Map<String, dynamic> map) {
    return ReminderModel(
      medicine: map['medicine'],
      time: map['time'],
      days: List<String>.from(map['days']),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory ReminderModel.fromJson(String source) {
    return ReminderModel.fromMap(jsonDecode(source));
  }
}