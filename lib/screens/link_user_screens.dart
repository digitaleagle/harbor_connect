import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/user_profile.dart';
import '../services/database_service.dart';
import 'people_screens.dart';

// autoDispose so that logging out drops the stream. Otherwise it would keep the "permission denied"
//    error from being signed out, and still show it after the next login.
final usersProvider = StreamProvider.autoDispose<List<UserProfile>>((ref) {
  return ref.watch(databaseServiceProvider).getUsers();
});

/// The logins that no member points to yet, newest first.
final unlinkedUsersProvider = Provider.autoDispose<AsyncValue<List<UserProfile>>>((ref) {
  final usersAsync = ref.watch(usersProvider);
  final membersAsync = ref.watch(membersProvider);
  if (usersAsync.hasError) return AsyncValue.error(usersAsync.error!, usersAsync.stackTrace!);
  if (membersAsync.hasError) return AsyncValue.error(membersAsync.error!, membersAsync.stackTrace!);

  final users = usersAsync.value;
  final members = membersAsync.value;
  // Until the members arrive, every user would look unlinked
  if (users == null || members == null) return const AsyncValue.loading();

  final linked = membersByUserUid(members);
  return AsyncValue.data(
    users.where((user) => !linked.containsKey(user.uid)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );
});

Map<String, Member> membersByUserUid(List<Member> members) => {
      for (final member in members)
        if (member.userUid?.isNotEmpty ?? false) member.userUid!: member,
    };

String _userTitle(UserProfile user) {
  if (user.displayName.isNotEmpty) return user.displayName;
  return user.email.isNotEmpty ? user.email : user.uid;
}

/// The user's photo, or their initial when there is no photo or it can't be loaded.
class UserAvatar extends StatelessWidget {
  final UserProfile user;
  const UserAvatar({required this.user, super.key});

  @override
  Widget build(BuildContext context) {
    final hasPhoto = user.photoUrl.isNotEmpty;
    return CircleAvatar(
      foregroundImage: hasPhoto ? NetworkImage(user.photoUrl) : null,
      onForegroundImageError: hasPhoto ? (_, _) {} : null,
      child: Text(_userTitle(user).characters.first.toUpperCase()),
    );
  }
}

/// Lets the user choose a login. Pops with the chosen [UserProfile].
class UserPickerDialog extends ConsumerWidget {
  final String? memberGuid; // The member being edited, whose own login stays selectable
  final String? selectedUid;
  const UserPickerDialog({this.memberGuid, this.selectedUid, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersProvider);
    final membersAsync = ref.watch(membersProvider);

    Widget content;
    if (usersAsync.hasError || membersAsync.hasError) {
      content = Text("Error loading users: ${usersAsync.error ?? membersAsync.error}");
    } else if (!usersAsync.hasValue || !membersAsync.hasValue) {
      content = const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
    } else {
      content = _buildList(context, usersAsync.requireValue, membersByUserUid(membersAsync.requireValue));
    }

    return AlertDialog(
      title: const Text('Choose a User'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      content: SizedBox(width: 400, child: content),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ],
    );
  }

  Widget _buildList(BuildContext context, List<UserProfile> allUsers, Map<String, Member> linked) {
    if (allUsers.isEmpty) return const Text("No users found.", textAlign: TextAlign.center);

    Member? otherMember(UserProfile user) {
      final member = linked[user.uid];
      return member?.guid == memberGuid ? null : member;
    }

    // Available users first, then by name
    final users = [...allUsers]..sort((a, b) {
        final aTaken = otherMember(a) != null;
        final bTaken = otherMember(b) != null;
        if (aTaken != bTaken) return aTaken ? 1 : -1;
        return _userTitle(a).toLowerCase().compareTo(_userTitle(b).toLowerCase());
      });

    return ListView.builder(
      shrinkWrap: true,
      itemCount: users.length,
      itemBuilder: (context, index) {
        final user = users[index];
        final member = otherMember(user);
        return ListTile(
          leading: UserAvatar(user: user),
          title: Text(_userTitle(user)),
          subtitle: Text([
            if (user.email.isNotEmpty) user.email,
            // Tells apart two logins that have the same name and email
            user.uid,
            if (member != null) 'Already linked to ${member.firstName} ${member.lastName}',
          ].join('\n')),
          // A login can only belong to one member
          enabled: member == null,
          selected: user.uid == selectedUid,
          trailing: user.uid == selectedUid ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, user),
        );
      },
    );
  }
}

/// The message on the main screen about logins without a member. Takes no space when there are none.
class UnlinkedUsersBanner extends ConsumerWidget {
  const UnlinkedUsersBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Also empty on an error: people who aren't allowed to read the users can't do this job anyway
    final users = ref.watch(unlinkedUsersProvider).value ?? const [];
    if (users.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final single = users.length == 1;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: colors.tertiaryContainer,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        textColor: colors.onTertiaryContainer,
        iconColor: colors.onTertiaryContainer,
        leading: const Icon(Icons.person_add_alt_1),
        title: Text(single
            ? '${_userTitle(users.first)} is not linked to a member'
            : '${users.length} users are not linked to a member'),
        subtitle: const Text('Tap to pick a member or create a new one'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => single
            ? context.push('/link-users/member', extra: users.first)
            : context.push('/link-users'),
      ),
    );
  }
}

/// Lists the logins without a member, for when there is more than one.
class LinkUsersScreen extends ConsumerWidget {
  const LinkUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Users Without a Member')),
      body: ref.watch(unlinkedUsersProvider).when(
            data: (users) => users.isEmpty
                ? const Center(child: Text("Every user is linked to a member."))
                : ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return ListTile(
                        leading: UserAvatar(user: user),
                        title: Text(_userTitle(user)),
                        subtitle: Text(user.email),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/link-users/member', extra: user),
                      );
                    },
                  ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text("Error: $err")),
          ),
    );
  }
}

/// Links one login to an existing member, or to a new one.
class LinkMemberScreen extends ConsumerStatefulWidget {
  final UserProfile user;
  const LinkMemberScreen({required this.user, super.key});

  @override
  ConsumerState<LinkMemberScreen> createState() => _LinkMemberScreenState();
}

class _LinkMemberScreenState extends ConsumerState<LinkMemberScreen> {
  String _search = '';
  bool _isSaving = false;

  Future<void> _createMember() async {
    final created = await context.push<bool>('/link-users/new-member', extra: widget.user);
    if (created == true && mounted) context.pop();
  }

  Future<void> _linkMember(Member member) async {
    final memberName = '${member.firstName} ${member.lastName}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Link Member'),
        content: Text('Link ${_userTitle(widget.user)} to $memberName? '
            "This login gets the permissions from the member's roles."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Link')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(databaseServiceProvider).saveMember(member.withUserUid(widget.user.uid));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Linked to $memberName')),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to link member: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Link User to Member')),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: UserAvatar(user: widget.user),
                  title: Text(_userTitle(widget.user)),
                  subtitle: Text(widget.user.email),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ElevatedButton.icon(
                    onPressed: _createMember,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Create New Member'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Or pick an existing member',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => setState(() => _search = value.trim().toLowerCase()),
                  ),
                ),
                Expanded(child: _buildMembers()),
              ],
            ),
    );
  }

  Widget _buildMembers() {
    return ref.watch(membersProvider).when(
          data: (allMembers) {
            // Members that already have a login are left out, so that none gets replaced by accident
            final members = allMembers
                .where((m) => m.userUid?.isEmpty ?? true)
                .where((m) => '${m.firstName} ${m.lastName}'.toLowerCase().contains(_search))
                .toList()
              ..sort((a, b) => '${a.lastName} ${a.firstName}'
                  .toLowerCase()
                  .compareTo('${b.lastName} ${b.firstName}'.toLowerCase()));
            if (members.isEmpty) {
              return const Center(child: Text("No members without a user found."));
            }
            return ListView.builder(
              itemCount: members.length,
              itemBuilder: (context, index) {
                final member = members[index];
                return ListTile(
                  title: Text('${member.firstName} ${member.lastName}'),
                  subtitle: member.active ? null : const Text('Inactive'),
                  trailing: const Icon(Icons.link),
                  onTap: () => _linkMember(member),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: Text("Error: $err")),
        );
  }
}
