import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/capability_unavailable_message.dart';
import 'package:yalla_5roga/core/widgets/transportation_mode_selector.dart';

class TransportationPreferenceForm extends StatelessWidget {
  const TransportationPreferenceForm({super.key, required this.provider});

  final TransportationPreferencesProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (provider.readFailure case final failure?) {
      return AppErrorState(
        message: FailureMessageMapper.localize(failure, l10n),
        onRetry: provider.refresh,
      );
    }
    final preference = provider.preference;
    if (preference == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final unavailable = provider.allRoutesUnavailable;
    return ListView(
      padding: Responsive.pagePadding(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.transportationDefault,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(l10n.transportationDefaultHint),
                const SizedBox(height: 8),
                TransportationModeSelector(
                  value: preference.defaultMode,
                  onChanged: provider.isLoading || provider.isSaving
                      ? null
                      : provider.update,
                ),
                if (provider.isSaving) const LinearProgressIndicator(),
                if (provider.writeFailure case final failure?)
                  Semantics(
                    liveRegion: true,
                    child: Text(FailureMessageMapper.localize(failure, l10n)),
                  ),
                if (unavailable) ...[
                  const SizedBox(height: 16),
                  CapabilityUnavailableMessage(
                    reasonCode:
                        provider.capabilities.first.unavailabilityReasonCode,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
