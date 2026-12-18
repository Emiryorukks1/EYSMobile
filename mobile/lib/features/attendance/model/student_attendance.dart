enum AttendanceStatus { present, absent, late, excused }

class StudentAttendance {
  final String id;
  final String name;
  final AttendanceStatus status;
  final String? note;

  StudentAttendance({
    required this.id,
    required this.name,
    this.status = AttendanceStatus.present,
    this.note,
  });

  StudentAttendance copyWith({
    String? id,
    String? name,
    AttendanceStatus? status,
    String? note,
  }) {
    return StudentAttendance(
      id: id ?? this.id,
      name: name ?? this.name,
      status: status ?? this.status,
      note: note ?? this.note,
    );
  }
}
