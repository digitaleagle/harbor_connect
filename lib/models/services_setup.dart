import 'package:uuid/uuid.dart';

class ServiceType {
  late final String guid;
  final String serviceName;
  final String dayOfTheWeek;
  final String serviceTime;
  final List<String> positionGuids;

  ServiceType({
    String? guid,
    required this.serviceName,
    required this.dayOfTheWeek,
    required this.serviceTime,
    this.positionGuids = const [],
  }) {
    if(guid == null) {
      this.guid = const Uuid().v4();
    } else {
      this.guid = guid;
    }
  }

  /// Reads [serviceTime], which is typed in by hand, as a 24-hour time.
  /// Accepts styles like "7:00p", "7:00 PM", "7 p.m." and "19:00".
  /// Returns midnight if no time is found.
  ({int hour, int minute}) get startTime {
    final timePattern = RegExp(
      r'(\d{1,2})(?::\s*(\d{1,2}))?\s*(?:([ap])(?:\.?m\.?)?(?![a-z]))?',
      caseSensitive: false,
    );
    for (final match in timePattern.allMatches(serviceTime)) {
      final minuteText = match.group(2);
      final amPm = match.group(3)?.toLowerCase();
      if (minuteText == null && amPm == null) continue; // Just a number, not a time

      int hour = int.parse(match.group(1)!);
      final minute = int.parse(minuteText ?? '0');
      if (hour > 23 || minute > 59) continue;

      if (amPm == 'p' && hour < 12) hour += 12;
      if (amPm == 'a' && hour == 12) hour = 0;
      return (hour: hour, minute: minute);
    }
    return (hour: 0, minute: 0);
  }

  /// Converts a JSON map into a ServiceType instance
  factory ServiceType.fromJson(Map<String, dynamic> json) {
    return ServiceType(
      guid: json['guid'] as String,
      serviceName: json['serviceName'] as String,
      dayOfTheWeek: json['dayOfTheWeek'] as String,
      serviceTime: json['serviceTime'] as String,
      positionGuids: (json['positionGuids'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
    );
  }

  /// Converts a ServiceType instance into a JSON map
  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'serviceName': serviceName,
      'dayOfTheWeek': dayOfTheWeek,
      'serviceTime': serviceTime,
      'positionGuids': positionGuids,
    };
  }
}

class Position {
  final String guid;
  final String positionName;
  final String team;
  final bool active;

  Position({
    required this.guid,
    required this.positionName,
    required this.team,
    this.active = true,
  });

  /// Converts a JSON map into a Position instance
  factory Position.fromJson(Map<String, dynamic> json) {
    return Position(
      guid: json['guid'] as String,
      positionName: json['positionName'] as String,
      team: json['team'] as String,
      // Positions saved before this field existed are treated as active
      active: json['active'] as bool? ?? true,
    );
  }

  /// Converts a Position instance into a JSON map
  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'positionName': positionName,
      'team': team,
      'active': active,
    };
  }
}

class Role {
  final String guid;
  final String roleName;
  final bool isServiceEditor;
  final bool isMemberManager;
  final bool isSuperuser;

  Role({
    required this.guid,
    required this.roleName,
    this.isServiceEditor = false,
    this.isMemberManager = false,
    this.isSuperuser = false,
  });

  factory Role.fromJson(Map<String, dynamic> json) {
    return Role(
      guid: json['guid'] as String? ?? '',
      roleName: json['roleName'] as String? ?? '',
      isServiceEditor: json['isServiceEditor'] as bool? ?? false,
      isMemberManager: json['isMemberManager'] as bool? ?? false,
      isSuperuser: json['isSuperuser'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'roleName': roleName,
      'isServiceEditor': isServiceEditor,
      'isMemberManager': isMemberManager,
      'isSuperuser': isSuperuser,
    };
  }
}

class Team {
  final String guid;
  final String name;
  final String notes;

  Team({
    required this.guid,
    required this.name,
    this.notes = '',
  });

  factory Team.fromJson(Map<String, dynamic> json) {
    return Team(
      guid: json['guid'] as String? ?? '',
      name: json['name'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'name': name,
      'notes': notes,
    };
  }
}
