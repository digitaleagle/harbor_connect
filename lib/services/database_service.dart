// lib/services/database_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lbc_harbor_connect/models/services_setup.dart';
import '../models/user_profile.dart';
import '../models/service.dart';

final databaseServiceProvider = Provider((ref) => DatabaseService());

class DatabaseService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Save or overwrite a user profile inside the 'users' collection
  Future<void> saveUserProfile(UserProfile profile) async {
    try {
      await _db
          .collection('users')
          .doc(profile.uid) // Use the user's explicit UID as the Document ID
          .set(profile.toJson(), SetOptions(merge: true)); // Merge prevents wiping existing fields
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Fetch a user profile once as a Future
  Future<UserProfile?> getUserProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return UserProfile.fromJson(doc.data()!);
  }

  // Stream all user profiles
  Stream<List<UserProfile>> getUsers() {
    return _db.collection('users').snapshots().map((snapshot) {
      return snapshot.docs
          // The document ID is the real UID, whatever the uid field says
          .map((doc) => UserProfile.fromJson({...doc.data(), 'uid': doc.id}))
          .toList();
    });
  }

  // Save or overwrite a service type inside the 'church-services' collection
  Future<void> saveServiceType(ServiceType service) async {
    try {
      await _db
          .collection('church-services-type')
          .doc(service.guid) // Use the service's explicit GUID as the Document ID
          .set(service.toJson(), SetOptions(merge: true)); // Merge prevents wiping existing fields
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Fetch a service type once as a Future
  Future<ServiceType?> getServiceType(String uid) async {
    final doc = await _db.collection('church-services-type').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return ServiceType.fromJson(doc.data()!);
  }

  // Stream all service types
  Stream<List<ServiceType>> getServiceTypes() {
    return _db.collection('church-services-type').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => ServiceType.fromJson(doc.data()))
          .toList();
    });
  }

  // Save or overwrite a position inside the 'positions' collection
  Future<void> savePosition(Position position) async {
    try {
      await _db
          .collection('positions')
          .doc(position.guid)
          .set(position.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Stream all positions
  Stream<List<Position>> getPositions() {
    return _db.collection('positions').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Position.fromJson(doc.data()))
          .toList();
    });
  }

  // Save or overwrite a member inside the 'members' collection
  Future<void> saveMember(Member member) async {
    try {
      await _db
          .collection('members')
          .doc(member.guid)
          .set(member.toJson(), SetOptions(merge: true));

      if(member.userUid != null && member.userUid!.isNotEmpty) {
        // Build permissions list
        List<String> permissions = [];
        for(var roleGuid in member.roleGuids) {
          var role = await getRole(roleGuid);
          if(role != null) {
            var roleJson = role.toJson();
            for(var key in roleJson.keys) {
              if(key != 'guid' && key != 'roleName' && roleJson[key] == true) {
                String permission = key;
                if (permission.startsWith('is') && permission.length > 2) {
                  permission = permission.substring(2, 3).toLowerCase() + permission.substring(3);
                }
                if(!permissions.contains(permission)) {
                  permissions.add(permission);
                }
              }
            }
          }
        }
        Map<String, dynamic> securityObj = {
          "guid": member.guid,
          // just for ease troubleshooting from the firebase console
          "name": "${member.firstName} ${member.lastName}",
          "permissions": permissions,
        };
        await _db
            .collection('memberSecurity')
            .doc(member.userUid)
            .set(securityObj, SetOptions(merge: false));
      }
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Stream all members
  Stream<List<Member>> getMembers() {
    return _db.collection('members').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Member.fromJson(doc.data()))
          .toList();
    });
  }

  // Stream whether any member is linked to this login
  Stream<bool> isLinkedToMember(String uid) async* {
    final query = _db.collection('members').where('userUid', isEqualTo: uid).limit(1);
    while (true) {
      try {
        await for (final snapshot in query.snapshots(includeMetadataChanges: true)) {
          // An empty cache only means that the server hasn't answered yet
          if (snapshot.docs.isEmpty && snapshot.metadata.isFromCache) continue;
          yield snapshot.docs.isNotEmpty;
        }
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
      // The rules may keep new users from reading members at all. That ends the stream, so keep
      //    asking until someone links them.
      yield false;
      await Future.delayed(const Duration(seconds: 15));
    }
  }

  // Save or overwrite a role inside the 'roles' collection
  Future<void> saveRole(Role role) async {
    try {
      await _db
          .collection('roles')
          .doc(role.guid)
          .set(role.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Stream all roles
  Stream<List<Role>> getRoles() {
    return _db.collection('roles').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Role.fromJson(doc.data()))
          .toList();
    });
  }

  Future<Role?> getRole(String guid) async {
    final doc = await _db.collection('roles').doc(guid).get();
    if (!doc.exists || doc.data() == null) return null;
    return Role.fromJson(doc.data()!);
  }

  // Save or overwrite a team inside the 'teams' collection
  Future<void> saveTeam(Team team) async {
    try {
      await _db
          .collection('teams')
          .doc(team.guid)
          .set(team.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Stream all teams
  Stream<List<Team>> getTeams() {
    return _db.collection('teams').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Team.fromJson(doc.data()))
          .toList();
    });
  }

  // Save a service instance to 'services'
  Future<void> saveServiceInstance(ServiceInstance instance) async {
    try {
      final data = instance.toJson();
      await _db
          .collection('services')
          .doc(instance.guid)
          // Replace each field whole. merge: true would also merge inside the assignments map,
          //    so assignments that were removed would never be deleted.
          .set(data, SetOptions(mergeFields: data.keys.toList()));
    } catch (e) {
      throw Exception('Database Write Failure: $e');
    }
  }

  // Stream all scheduled services
  Stream<List<ServiceInstance>> getScheduledServices() {
    return _db.collection('services').orderBy('date').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => ServiceInstance.fromJson(doc.data()))
          .toList();
    });
  }

  // Every collection the app stores data in. Add new collections here so they get exported and imported.
  static const exportCollections = [
    'users',
    'church-services-type',
    'positions',
    'roles',
    'teams',
    'members',
    'memberSecurity',
    'services',
  ];

  // Fetch every document in a collection exactly as stored, keyed by document ID.
  //    Always reads from the server: when offline, the default would quietly return only
  //    whatever happens to be cached, and the export would be incomplete.
  Future<Map<String, Map<String, dynamic>>> getRawCollection(String name) async {
    final snapshot = await _db.collection(name).get(const GetOptions(source: Source.server));
    return {for (final doc in snapshot.docs) doc.id: doc.data()};
  }

  // Imports are only ever allowed into this project
  static const importProjectId = 'harbor-connect-dev';

  // The project the app is really connected to, which decides where writes end up
  String get projectId => _db.app.options.projectId;

  bool get canImport => projectId == importProjectId;

  DocumentReference<Map<String, dynamic>> documentAt(String path) => _db.doc(path);

  // Write raw documents, keyed by document ID, replacing any that already have the same ID.
  //    Documents that aren't in [docs] are left alone.
  Future<void> writeRawDocuments(String collection, Map<String, Map<String, dynamic>> docs) async {
    if (!canImport) {
      throw StateError('Importing is only allowed into $importProjectId, not $projectId');
    }
    final batch = _db.batch();
    docs.forEach((id, data) => batch.set(_db.collection(collection).doc(id), data));
    // Without a connection, commit() would wait forever
    await batch.commit().timeout(
      const Duration(seconds: 60),
      onTimeout: () => throw Exception(
        'No answer from Firebase after 60 seconds. These records may still be saved once the connection returns.',
      ),
    );
  }

}
