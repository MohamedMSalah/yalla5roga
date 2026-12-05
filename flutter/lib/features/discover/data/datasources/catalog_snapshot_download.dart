import 'catalog_snapshot.dart';

Future<CatalogTransferCheckpoint?> readCatalogTransferCheckpoint(
  String scope, {
  bool includeDeltas = false,
}) async => null;

Future<void> pruneCommittedCatalogTransfers(
  String scope,
  CompactCatalogState state,
) async {}

Future<void> retainCatalogDeltaTransfers(
  String scope,
  Set<String> digests,
) async {}

Future<CatalogPreparedArtifact> prepareCatalogArtifact(
  CatalogSnapshotDescriptor snapshot,
  CatalogArtifactFetch fetch, {
  required String scope,
  required String generation,
  required String revision,
  bool delta = false,
  CatalogDeltaProgress? deltaProgress,
  String? cacheDirectory,
  Future<void>? cancelled,
  CatalogArtifactProgress? onProgress,
}) => throw UnsupportedError('Catalog distribution requires native storage');
