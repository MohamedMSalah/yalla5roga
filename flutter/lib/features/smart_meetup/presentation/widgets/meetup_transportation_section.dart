import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import '../../domain/entities/meetup_transportation.dart';
import '../../domain/repositories/meetup_transportation_repository.dart';
import '../../domain/usecases/get_meetup_transportation.dart';
import '../providers/meetup_search_provider.dart';
import '../providers/meetup_transportation_provider.dart';
import 'meetup_transportation_row.dart';
import 'meetup_transportation_states.dart';

class MeetupTransportationSection extends StatelessWidget {
  const MeetupTransportationSection({
    super.key,
    required this.search,
    required this.request,
    required this.account,
    required this.expiresAt,
  });

  final MeetupSearchProvider search;
  final MeetupTransportationRequest request;
  final String account;
  final DateTime expiresAt;

  @override
  Widget build(BuildContext context) {
    final ownsAccount = context.select(
      (AuthProvider auth) => auth.isAuthenticated && auth.user?.id == account,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text(
          context.l10n.meetupHowToGetThere,
          style: context.texts.titleMedium,
        ),
        ListenableBuilder(
          listenable: search,
          builder: (context, _) {
            final results = search.currentResults;
            if (!ownsAccount ||
                !search.canUsePlaces ||
                results == null ||
                results.inputVersion != request.inputVersion ||
                !results.recommendations.any(
                  (row) =>
                      row.place.id == request.placeId &&
                      row.discoveryBatchId == request.calculationId,
                )) {
              return const MeetupTransportationUnavailableState();
            }
            return _CurrentTransportation(
              key: ValueKey((account, request, expiresAt)),
              expiresAt: expiresAt,
              account: account,
              request: request,
            );
          },
        ),
      ],
    );
  }
}

class _CurrentTransportation extends StatefulWidget {
  const _CurrentTransportation({
    super.key,
    required this.expiresAt,
    required this.account,
    required this.request,
  });
  final DateTime expiresAt;
  final String account;
  final MeetupTransportationRequest request;

  @override
  State<_CurrentTransportation> createState() => _CurrentTransportationState();
}

class _CurrentTransportationState extends State<_CurrentTransportation> {
  late final MeetupTransportationProvider _transport;
  Timer? _expiry;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _transport = MeetupTransportationProvider(
      GetMeetupTransportation(context.read<MeetupTransportationRepository>()),
      widget.account,
      widget.request,
    );
    final remaining = widget.expiresAt.difference(DateTime.now());
    _expired = remaining <= Duration.zero;
    if (_expired) return;
    _expiry = Timer(remaining, () {
      _transport.clear();
      setState(() => _expired = true);
    });
    unawaited(_transport.load());
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _transport.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _transport,
    builder: (context, _) {
      final l10n = context.l10n;
      final options = _transport.options;
      if (_expired) {
        return const MeetupTransportationUnavailableState();
      }
      if (_transport.loading) {
        return const MeetupTransportationLoadingSkeleton();
      }
      if (_transport.failure case final failure?) {
        final retry = !const {401, 403, 404, 409}.contains(failure.statusCode);
        return retry
            ? MeetupTransportationUnavailableState(
                message: l10n.meetupTransportationError,
                retry: _transport.load,
              )
            : const MeetupTransportationUnavailableState();
      }
      if (options == null || options.isEmpty) {
        return MeetupTransportationUnavailableState(
          message: l10n.meetupTransportationEmpty,
        );
      }
      if (options.every(
        (row) =>
            row.availability ==
            MeetupTransportAvailability.startingLocationRequired,
      )) {
        return MeetupTransportationUnavailableState(
          message: l10n.meetupTransportationLocation,
        );
      }
      if (options.every(
        (row) =>
            row.availability == MeetupTransportAvailability.consentRequired,
      )) {
        return MeetupTransportationUnavailableState(
          message: l10n.meetupTransportationConsent,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          if (!options.any((option) => option.isAvailable))
            const MeetupTransportationUnavailableState(),
          for (final option in options) MeetupTransportationRow(option: option),
          if (options.any(
            (option) =>
                option.availability ==
                MeetupTransportAvailability.temporarilyUnavailable,
          ))
            MeetupTransportationRetry(onPressed: _transport.load),
        ],
      );
    },
  );
}
