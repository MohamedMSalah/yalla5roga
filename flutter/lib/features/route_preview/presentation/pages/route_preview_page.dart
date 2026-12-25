import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/places/place_location.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/route_preview/presentation/providers/route_preview_provider.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/route_preview_content.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';

class RoutePreviewPage extends StatefulWidget {
  const RoutePreviewPage({
    super.key,
    required this.target,
    this.fallbackDestination,
  });

  final RoutePreviewTarget target;

  /// Optional confirmed venue location so external navigation remains
  /// available even when route preview calculation is unavailable or offline.
  final PlaceLocation? fallbackDestination;

  @override
  State<RoutePreviewPage> createState() => _RoutePreviewPageState();
}

class _RoutePreviewPageState extends State<RoutePreviewPage> {
  late final String? _openingAccount = context.read<AuthProvider>().user?.id;
  late final int _openingSession = context
      .read<SavedLocationsProvider>()
      .session;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final account = context.select(
      (AuthProvider auth) => auth.isAuthenticated ? auth.user?.id : null,
    );
    final saved = context.read<SavedLocationsProvider>();
    final session = context.select((SavedLocationsProvider p) => p.session);
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.routePreviewTitle)),
      body:
          account == null ||
              account != _openingAccount ||
              session != _openingSession
          ? Center(child: Text(context.l10n.errorSessionExpired))
          : ChangeNotifierProvider(
              key: ValueKey((account, session, widget.target)),
              create: (_) => RoutePreviewProvider(
                context.read<RoutePreviewRepository>(),
                account,
                widget.target,
                () =>
                    auth.isAuthenticated &&
                    auth.user?.id == account &&
                    saved.matchesSession(session),
              ),
              child: RoutePreviewContent(
                target: widget.target,
                fallbackDestination: widget.fallbackDestination,
              ),
            ),
    );
  }
}
