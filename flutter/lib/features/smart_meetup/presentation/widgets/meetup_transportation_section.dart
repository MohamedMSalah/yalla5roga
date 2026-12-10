import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_transportation.dart';
import '../../domain/repositories/meetup_transportation_repository.dart';
import '../../domain/usecases/get_meetup_transportation.dart';
import '../providers/meetup_search_provider.dart';
import '../providers/meetup_transportation_provider.dart';
import 'meetup_transportation_row.dart';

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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: search,
    builder: (context, _) {
      if (!search.canUsePlaces ||
          search.search?.inputVersion != request.inputVersion) {
        return _TransportationContent(
          message: context.l10n.meetupTransportationUnavailable,
        );
      }
      return _CurrentTransportation(
        key: ValueKey(request),
        expiresAt: expiresAt,
        account: account,
        request: request,
      );
    },
  );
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
        return _TransportationContent(
          message: l10n.meetupTransportationUnavailable,
        );
      }
      if (_transport.loading) {
        return _TransportationContent(
          message: l10n.meetupTransportationLoading,
          loading: true,
        );
      }
      if (_transport.failure case final failure?) {
        final retry = !const {401, 403, 404, 409}.contains(failure.statusCode);
        return _TransportationContent(
          message: retry
              ? l10n.meetupTransportationError
              : l10n.meetupTransportationUnavailable,
          retry: retry ? _transport.load : null,
        );
      }
      if (options == null || options.isEmpty) {
        return _TransportationContent(message: l10n.meetupTransportationEmpty);
      }
      if (options.every(
        (row) =>
            row.availability ==
            MeetupTransportAvailability.startingLocationRequired,
      )) {
        return _TransportationContent(
          message: l10n.meetupTransportationLocation,
        );
      }
      if (options.every(
        (row) =>
            row.availability == MeetupTransportAvailability.consentRequired,
      )) {
        return _TransportationContent(
          message: l10n.meetupTransportationConsent,
        );
      }
      return _TransportationContent(
        message: options.any((option) => option.isBest)
            ? null
            : l10n.meetupTransportationEmpty,
        retry:
            options.any(
              (option) =>
                  option.availability ==
                  MeetupTransportAvailability.temporarilyUnavailable,
            )
            ? _transport.load
            : null,
        options: options,
      );
    },
  );
}

class _TransportationContent extends StatelessWidget {
  const _TransportationContent({
    this.message,
    this.loading = false,
    this.retry,
    this.options = const [],
  });

  final String? message;
  final bool loading;
  final VoidCallback? retry;
  final List<MeetupTransportationOption> options;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.xs,
    children: [
      Text(
        context.l10n.meetupYourTransportation,
        style: context.texts.titleMedium,
      ),
      if (loading) const LinearProgressIndicator(),
      if (message case final text?)
        Semantics(
          liveRegion: true,
          child: Text(text, style: context.texts.bodySmall),
        ),
      for (final option in options) MeetupTransportationRow(option: option),
      if (retry != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(onPressed: retry, child: Text(context.l10n.retry)),
        ),
    ],
  );
}
