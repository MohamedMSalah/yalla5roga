import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';

class LocationRequestSetupPage extends StatelessWidget {
  const LocationRequestSetupPage({
    super.key,
    required this.sessionId,
    required this.account,
  });

  final String sessionId;
  final String account;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isAuthenticated && auth.user?.id == account) {
      return const MyLocationsPage();
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.myLocations)),
      body: SafeArea(
        child: Center(child: Text(context.l10n.errorSessionExpired)),
      ),
    );
  }
}
