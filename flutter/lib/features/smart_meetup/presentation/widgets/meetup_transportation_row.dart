import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/core/widgets/transportation_mode_chip.dart';

import '../../domain/entities/meetup_transportation.dart';

class MeetupTransportationRow extends StatelessWidget {
  const MeetupTransportationRow({super.key, required this.option});

  final MeetupTransportationOption option;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mode = TransportationMode.values
        .where((value) => value.code == option.mode.code)
        .firstOrNull;
    final label = mode == null
        ? l10n.transportationPublic
        : TransportationModeChip.label(l10n, mode);
    final details = switch (option.availability) {
      MeetupTransportAvailability.available =>
        '${l10n.routePreviewMinutes((option.durationSeconds! / 60).ceil())} · '
            '${l10n.catalogDistanceLabel(option.distanceMeters! / 1000)}',
      MeetupTransportAvailability.noRoute => l10n.meetupTransportationNoRoute,
      MeetupTransportAvailability.unsupported =>
        l10n.meetupTransportationUnsupported,
      MeetupTransportAvailability.temporarilyUnavailable =>
        l10n.meetupTransportationUnavailable,
      MeetupTransportAvailability.startingLocationRequired =>
        l10n.meetupTransportationLocation,
      MeetupTransportAvailability.consentRequired =>
        l10n.meetupTransportationConsent,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: MeetupTransportationIcon(mode: mode),
      title: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label),
          if (option.isAvailable && option.isBest)
            const MeetupTransportationBestChip(),
        ],
      ),
      subtitle: Text(details),
    );
  }
}

class MeetupTransportationIcon extends StatelessWidget {
  const MeetupTransportationIcon({super.key, required this.mode});

  final TransportationMode? mode;

  @override
  Widget build(BuildContext context) => Icon(
    mode == null
        ? Icons.directions_bus_outlined
        : TransportationModeChip.icon(mode),
    color: context.colors.primary,
    size: 22,
  );
}

class MeetupTransportationBestChip extends StatelessWidget {
  const MeetupTransportationBestChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    decoration: BoxDecoration(
      color: context.colors.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadii.small),
    ),
    child: Text(
      context.l10n.meetupTransportationBest,
      style: context.texts.labelSmall?.copyWith(
        color: context.colors.onPrimaryContainer,
      ),
    ),
  );
}
