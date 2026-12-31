import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_router.dart';
import '../services/database_service.dart';

// The person new users are told to wait for
const _confirmerName = 'Stephen Phillips';

/// Whether the signed-in user is linked to a member. Updates by itself once they are.
final isLinkedProvider = StreamProvider.autoDispose<bool>((ref) {
  final uid = ref.watch(authProvider.select((user) => user?.firebaseUser?.uid));
  if (uid == null) return Stream.value(false);
  return ref.watch(databaseServiceProvider).isLinkedToMember(uid);
});

/// Covers the whole app, whatever the address, until the signed-in user is linked to a member.
///
/// This only hides the screens. What a user can read or change is up to the Firestore rules.
class MemberGate extends ConsumerWidget {
  final Widget child;
  const MemberGate({required this.child, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider)?.firebaseUser;
    if (user == null) return child; // The router shows the login screen

    final linked = ref.watch(isLinkedProvider);
    // Checked first, so that a passing error doesn't close the screen someone is working in
    if (linked.value == true) return child;

    final textTheme = Theme.of(context).textTheme;
    final List<Widget> message;
    if (linked.hasError) {
      message = [
        Text("Couldn't check your account: ${linked.error}", textAlign: TextAlign.center),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => ref.invalidate(isLinkedProvider),
          child: const Text('Try Again'),
        ),
      ];
    } else if (!linked.hasValue) {
      message = const [CircularProgressIndicator()];
    } else {
      message = [
        const Icon(Icons.hourglass_top, size: 64),
        const SizedBox(height: 16),
        Text('Waiting for confirmation', style: textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        const Text(
          'Your account needs to be confirmed by $_confirmerName before you can use Harbor Connect.',
          textAlign: TextAlign.center,
        ),
        if (user.email?.isNotEmpty ?? false) ...[
          const SizedBox(height: 16),
          Text('Signed in as ${user.email}', style: textTheme.bodySmall, textAlign: TextAlign.center),
        ],
      ];
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Harbor Connect'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                ...message,
                const SizedBox(height: 24),
                TextButton.icon(
                  onPressed: () => ref.read(authProvider.notifier).logout(),
                  icon: const Icon(Icons.logout),
                  label: const Text('Logout'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
