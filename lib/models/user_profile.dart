// lib/models/user_profile.dart
class UserProfile {
  final String uid;
  final String email;
  final String displayName;
  final String photoUrl;
  final DateTime createdAt;

  UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.photoUrl,
    required this.createdAt,
  });

  // Convert Firebase DocumentSnapshot back into our clean model class
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      uid: json['uid'] ?? '',
      email: json['email'] ?? '',
      displayName: json['displayName'] ?? '',
      photoUrl: json['photoUrl'] ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
    );
  }

  /// A first and last name guessed from the display name. Blank for the 'New User' placeholder
  /// that email sign-ups get.
  (String, String) get nameParts {
    final name = displayName.trim();
    if (name == 'New User') return ('', '');
    final split = name.lastIndexOf(' ');
    if (split < 0) return (name, '');
    return (name.substring(0, split).trim(), name.substring(split + 1));
  }

  // Convert our model class into a Map that Firestore can understand
  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}

class Member {
  final String guid;
  final String firstName;
  final String lastName;
  final String? familyGuid;
  final String? userUid;
  final String? cellPhone;
  final List<String> roleGuids;
  final List<String> positionGuids;
  final List<String> serviceTypeGuids;
  final bool active;

  Member({
    required this.guid,
    required this.firstName,
    required this.lastName,
    this.familyGuid,
    this.userUid,
    this.cellPhone,
    this.roleGuids = const [],
    this.positionGuids = const [],
    this.serviceTypeGuids = const [],
    this.active = true,
  });

  factory Member.fromJson(Map<String, dynamic> json) {
    return Member(
      guid: json['guid'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      familyGuid: json['familyGuid'] as String?,
      userUid: json['userUid'] as String?,
      cellPhone: json['cellPhone'] as String?,
      roleGuids: (json['roleGuids'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
      positionGuids: (json['positionGuids'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
      serviceTypeGuids: (json['serviceTypeGuids'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          [],
      active: json['active'] as bool? ?? true,
    );
  }

  /// The same member, linked to a different login
  Member withUserUid(String uid) => Member.fromJson({...toJson(), 'userUid': uid});

  Map<String, dynamic> toJson() {
    return {
      'guid': guid,
      'firstName': firstName,
      'lastName': lastName,
      'familyGuid': familyGuid,
      'userUid': userUid,
      'cellPhone': cellPhone,
      'roleGuids': roleGuids,
      'positionGuids': positionGuids,
      'serviceTypeGuids': serviceTypeGuids,
      'active': active,
    };
  }
}
