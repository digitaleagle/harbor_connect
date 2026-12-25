import 'package:intl/intl.dart';

class ServiceInstance {
  final String guid;
  final String serviceTypeGuid;
  final DateTime date;
  final Map<String, String> assignments; // Map<PositionGuid, MemberGuid>
  final List<String> extraPositionGuids; // Added to this service only, beyond its service type's positions

  ServiceInstance({
    required this.guid,
    required this.serviceTypeGuid,
    required this.date,
    required this.assignments,
    this.extraPositionGuids = const [],
  });

  factory ServiceInstance.fromJson(Map<String, dynamic> json) {
    return ServiceInstance(
      guid: json['guid'] as String,
      serviceTypeGuid: json['serviceTypeGuid'] as String,
      date: DateTime.parse(json['date'] as String),
      assignments: (json['assignments'] as Map<String, dynamic>?)?.map(
            (key, value) => MapEntry(key, value as String),
          ) ??
          {},
      extraPositionGuids: (json['extraPositionGuids'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'serviceTypeGuid': serviceTypeGuid,
      'date': date.toIso8601String(),
      'assignments': assignments,
      'extraPositionGuids': extraPositionGuids,
    };
  }
}
