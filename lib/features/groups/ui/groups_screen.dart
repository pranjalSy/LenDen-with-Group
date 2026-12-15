import 'package:flutter/material.dart';

import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/screen_scaffold.dart';

/// Groups tab. Phase 5 adds the group list, group detail and the editor.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ScreenScaffold(
      title: 'Groups',
      children: <Widget>[
        EmptyState(
          icon: Icons.groups_rounded,
          title: 'No groups yet',
          message: 'Make a group for friends you often split bills with.',
        ),
      ],
    );
  }
}
