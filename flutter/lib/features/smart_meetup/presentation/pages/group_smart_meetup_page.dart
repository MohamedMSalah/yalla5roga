import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/realtime_route.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_app_bar.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_list.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_result_handoff_model.dart';
import '../../domain/repositories/smart_meetup_repository.dart';
import '../providers/meetup_preferences_provider.dart';
import '../widgets/group_meetup_members.dart';
import '../widgets/group_meetup_preferences.dart';
import '../widgets/smart_meetup_network_gate.dart';
import 'smart_meetup_map_page.dart';

class GroupSmartMeetupPage extends StatefulWidget {
  const GroupSmartMeetupPage({
    super.key,
    required this.groupId,
    this.selectionLimit,
  });

  final String groupId;
  final int? selectionLimit;

  @override
  State<GroupSmartMeetupPage> createState() => _GroupSmartMeetupPageState();
}

class _GroupSmartMeetupPageState extends State<GroupSmartMeetupPage>
    with RealtimeRoute<GroupSmartMeetupPage> {
  late final AuthProvider _auth;
  late final GroupsProvider _groups;
  late final String? _account;
  late final MeetupPreferencesProvider _options;
  var _preferences = const MeetupPreferences();
  bool _opening = false;

  @override
  String get realtimeGroupId => widget.groupId;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _account = _auth.user?.id;
    _groups = context.read<GroupsProvider>()..openGroup(widget.groupId);
    _options = MeetupPreferencesProvider(
      context.read<SmartMeetupRepository>(),
      _account,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _account != _auth.user?.id) return;
      unawaited(_groups.ensureGroupLoaded(widget.groupId));
      unawaited(_options.loadOptions());
    });
  }

  Future<void> _editPreferences() async {
    final updated = await GroupMeetupPreferencesSheet.edit(
      context,
      _preferences,
      _options,
    );
    if (updated != null && mounted && _account == _auth.user?.id) {
      setState(() => _preferences = updated);
    }
  }

  Future<void> _start() async {
    if (_opening || _account == null || _account != _auth.user?.id) return;
    _opening = true;
    try {
      if (!await requireSmartMeetupNetwork(context) ||
          !mounted ||
          _account != _auth.user?.id) {
        return;
      }
      final selected = await Get.to<MeetupResultHandoffModel>(
        () => SmartMeetupMapPage(
          groupId: widget.groupId,
          options: _options.options,
          selectionLimit: widget.selectionLimit,
          searchPreferences: _preferences,
        ),
      );
      if (mounted && _account == _auth.user?.id && selected != null) {
        Navigator.of(context).pop(selected);
      }
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    _groups.closeGroup(widget.groupId);
    _options.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = context.select((AuthProvider auth) => auth.user?.id);
    final group = context.select(
      (GroupsProvider groups) =>
          account == _account ? groups.findById(widget.groupId) : null,
    );
    final l10n = context.l10n;
    return Scaffold(
      appBar: GroupPageAppBar(title: l10n.smartMeetup),
      body: GroupPageList(
        children: [
          ListenableBuilder(
            listenable: _options,
            builder: (context, _) => GroupMeetupPreferencesCard(
              preferences: _preferences,
              options: _options.options,
              onTap: account != null && account == _account
                  ? _editPreferences
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          GroupMeetupMembers(group: group),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: CustomButton(
              label: l10n.smartMeetupStartSearch,
              icon: Icons.search_rounded,
              onPressed: account != null && account == _account ? _start : null,
            ),
          ),
        ),
      ),
    );
  }
}
