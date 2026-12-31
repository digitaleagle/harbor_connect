import 'package:flutter/material.dart';

class MenuItem {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool isAction; // Does something right away (like logout) instead of opening a screen

  const MenuItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.isAction = false,
  });
}

class MenuSection {
  final String title;
  final List<MenuItem> items;

  const MenuSection({required this.title, required this.items});
}

/// A scrolling menu of titled sections, each one a card of tappable rows.
class MenuList extends StatelessWidget {
  final List<MenuSection> sections;
  final Widget? header; // Shown above the first section

  const MenuList({required this.sections, this.header, super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Center(
          child: ConstrainedBox(
            // Keeps the rows from stretching across a wide browser window
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ?header,
                for (final section in sections) ..._buildSection(context, section),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSection(BuildContext context, MenuSection section) {
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(
          section.title,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
        ),
      ),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (index, item) in section.items.indexed) ...[
              if (index > 0) const Divider(height: 1, indent: 72),
              _buildItem(theme, item),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _buildItem(ThemeData theme, MenuItem item) {
    final colors = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: item.isAction ? colors.errorContainer : colors.primaryContainer,
        foregroundColor: item.isAction ? colors.onErrorContainer : colors.onPrimaryContainer,
        child: Icon(item.icon),
      ),
      title: Text(item.title),
      subtitle: item.subtitle == null ? null : Text(item.subtitle!),
      trailing: item.isAction ? null : const Icon(Icons.chevron_right),
      onTap: item.onTap,
    );
  }
}
