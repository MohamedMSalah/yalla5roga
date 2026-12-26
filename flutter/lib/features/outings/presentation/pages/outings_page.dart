import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/outing_history_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_content.dart';

class OutingsPage extends StatefulWidget {
  const OutingsPage({super.key});
  @override
  State<OutingsPage> createState() => _OutingsFeedState();
}

class _OutingsFeedState extends State<OutingsPage> with WidgetsBindingObserver {
  late final AppSyncProvider _sync = context.read<AppSyncProvider>();
  late final OutingsProvider _outings = context.read<OutingsProvider>();
  bool _visible = false;
  bool _foreground = true;
  bool _retained = false;
  bool _feedOpen = false;
  bool _offline = false;
  bool _openingRoute = false;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateVisibility();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateVisibility();
  }

  void _updateVisibility() {
    final visible = _visible && _foreground;
    if (visible != _retained) {
      _retained = visible;
      if (visible) {
        _sync.retainRealtime(this, revalidate: false);
      } else {
        _sync.releaseRealtime(this);
      }
    }
    final feedOpen = visible && !_offline;
    if (feedOpen != _feedOpen) {
      _feedOpen = feedOpen;
      if (feedOpen) {
        _outings.openFeed(this);
      } else {
        _outings.closeFeed(this);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_feedOpen) _outings.closeFeed(this);
    if (_retained) _sync.releaseRealtime(this);
    super.dispose();
  }

  Future<void> _open(Widget Function() route) async {
    if (_openingRoute) return;
    _openingRoute = true;
    try {
      await Get.to<void>(route);
    } finally {
      _openingRoute = false;
    }
  }

  void _openVote(Outing outing) => unawaited(
    _open(
      () => EventPage(
        event: outing,
        initialSection: OutingDetailsSection.placeVoting,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final votes = context.select((OutingsProvider p) => p.activeVotes);
    final upcoming = context.select((OutingsProvider p) => p.upcoming);
    final status = context.select(
      (OutingsProvider p) => (loaded: p.hasLoaded, error: p.errorMessage),
    );
    final offline = context.select(
      (AppSyncProvider p) => p.status == SyncStatus.offline,
    );
    if (_offline != offline) {
      _offline = offline;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateVisibility();
      });
    }
    return OutingsFeedContent(
      votes: votes,
      upcoming: upcoming,
      status: status,
      offline: offline,
      onRetry: () => _outings.load(forceRefresh: true),
      onCreate: () => _open(() => const CreateOutingPage()),
      onHistory: () => _open(() => const OutingHistoryPage()),
      onOpenVote: _openVote,
      onOpenUpcoming: (outing) => _open(() => EventPage(event: outing)),
    );
  }
}
