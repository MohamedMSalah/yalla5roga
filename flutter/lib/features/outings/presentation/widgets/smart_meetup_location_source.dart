import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_result_handoff_model.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/pages/group_smart_meetup_page.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/pages/smart_meetup_map_page.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/smart_meetup_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_entry_selector.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_network_gate.dart';

class SmartMeetupLocationSource extends StatelessWidget {
  const SmartMeetupLocationSource({
    super.key,
    required this.onPick,
    this.onManual,
  });

  final VoidCallback? onPick, onManual;

  static Future<MeetupResultHandoffModel?> pick(
    BuildContext context, {
    required String? groupId,
    required int limit,
    required bool refresh,
  }) async {
    final auth = context.read<AuthProvider>();
    final owner = auth.user?.id;
    if (owner == null ||
        !await requireSmartMeetupNetwork(context) ||
        !context.mounted ||
        owner != auth.user?.id) {
      return null;
    }
    final chosenGroupId =
        groupId ?? await MeetupEntrySelector.pickGroupId(context);
    if (chosenGroupId == null || !context.mounted || owner != auth.user?.id) {
      return null;
    }
    Future<MeetupResultHandoffModel?> openPreferences() async =>
        Get.to<MeetupResultHandoffModel>(
          () => GroupSmartMeetupPage(
            groupId: chosenGroupId,
            selectionLimit: limit,
          ),
        );
    if (!refresh) return openPreferences();
    final meetup = SmartMeetupProvider(
      context.read<SmartMeetupRepository>(),
      chosenGroupId,
      owner,
    );
    final MeetupSession target;
    final MeetupFilterOptions? filterOptions;
    try {
      await meetup.open();
      if (!context.mounted || owner != auth.user?.id) return null;
      final session = meetup.session;
      if (session == null) {
        if (meetup.failure case final failure?) {
          AppSnackBar.showError(
            FailureMessageMapper.localize(failure, context.l10n),
          );
        }
        return null;
      }
      final options = await context.read<SmartMeetupRepository>().filterOptions(
        owner,
      );
      if (!context.mounted || owner != auth.user?.id) return null;
      filterOptions = options.fold((_) => null, (value) => value);
      target = session;
    } finally {
      meetup.dispose();
    }
    final activeOptions = filterOptions;
    if (activeOptions != null &&
        !activeOptions.supportsSelection(target.preferences)) {
      return openPreferences();
    }
    return Get.to<MeetupResultHandoffModel>(
      () => SmartMeetupMapPage(
        session: target,
        groupId: chosenGroupId,
        selectionLimit: limit,
        options: activeOptions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPick != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Opacity(
            opacity: enabled ? 1 : 0.55,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppPalette.sunsetGradient,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.all(1.5),
                child: Material(
                  color: p.isDark ? const Color(0xFF1A1430) : p.surface,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    onTap: onPick,
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: p.brandStrong,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              context.l10n.smartMeetup,
                              style: context.texts.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (onManual != null)
            TextButton(
              onPressed: onManual,
              child: Text(context.l10n.meetupManualLocation),
            ),
        ],
      ),
    );
  }
}
