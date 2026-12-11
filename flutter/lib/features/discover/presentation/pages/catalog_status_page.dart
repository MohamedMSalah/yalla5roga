import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/catalog_status_panel.dart';

class CatalogStatusPage extends StatelessWidget {
  const CatalogStatusPage({super.key, required this.catalog});

  final CatalogInstallationControl catalog;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.catalogStatusTitle)),
      body: SafeArea(child: CatalogStatusPanel(catalog: catalog)),
    );
  }
}
