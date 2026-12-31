import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_router.dart';
import '../widgets/menu_list.dart';
import 'link_user_screens.dart';

class MyHomePage extends ConsumerWidget {
  const MyHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text("Harbor Connect"),
      ),
      body: MenuList(
        header: const UnlinkedUsersBanner(),
        sections: [
          MenuSection(
            title: 'Services',
            items: [
              MenuItem(
                icon: Icons.edit_calendar_outlined,
                title: 'Schedule Service',
                subtitle: 'Plan a service and assign people',
                onTap: () => context.push('/schedule'),
              ),
              MenuItem(
                icon: Icons.event_note_outlined,
                title: 'Services List',
                subtitle: 'See the services already scheduled',
                onTap: () => context.push('/scheduled-list'),
              ),
              MenuItem(
                icon: Icons.calendar_month_outlined,
                title: "Month's Schedule",
                subtitle: 'View a whole month at once',
                onTap: () => context.push('/month-schedule'),
              ),
            ],
          ),
          MenuSection(
            title: 'People',
            items: [
              MenuItem(
                icon: Icons.low_priority,
                title: 'Next Up List',
                subtitle: 'Find who is due to serve next',
                onTap: () => context.push('/people/next-up'),
              ),
              MenuItem(
                icon: Icons.person_search_outlined,
                title: 'People Search',
                subtitle: 'Look up and edit members',
                onTap: () => context.push('/people/search'),
              ),
            ],
          ),
          MenuSection(
            title: 'Account',
            items: [
              MenuItem(
                icon: Icons.account_circle_outlined,
                title: 'My Profile',
                onTap: () => context.push('/profile'),
              ),
              MenuItem(
                icon: Icons.settings_outlined,
                title: 'Settings',
                onTap: () => context.push('/settings'),
              ),
              MenuItem(
                icon: Icons.logout,
                title: 'Logout',
                isAction: true,
                onTap: () => ref.read(authProvider.notifier).logout(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
