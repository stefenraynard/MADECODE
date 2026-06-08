class ReminderModel {
  final String id;
  final String medicine;
  final String time;
  final List<String> days;

  ReminderModel({
    this.id = '',
    required this.medicine,
    required this.time,
    required this.days,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medicine': medicine,
      'time': time,
      'days': days,
    };
  }

  factory ReminderModel.fromMap(Map<String, dynamic> map) {
    return ReminderModel(
      id: map['id'] ?? '',
      medicine: map['medicine'] ?? '',
      time: map['time'] ?? '',
      days: map['days'] != null ? List<String>.from(map['days']) : [],
    );
  }

  ReminderModel copyWith({
    String? id,
    String? medicine,
    String? time,
    List<String>? days,
  }) {
    return ReminderModel(
      id: id ?? this.id,
      medicine: medicine ?? this.medicine,
      time: time ?? this.time,
      days: days ?? this.days,
    );
  }
}