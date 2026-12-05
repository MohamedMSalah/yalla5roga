import 'dart:convert';

typedef CatalogSnapshotResponse = ({
  Stream<List<int>> bytes,
  int? contentLength,
  int status,
  String? contentRange,
  String? etag,
});

typedef CatalogArtifactFetch = Future<CatalogSnapshotResponse> Function(
  int offset,
  String? etag,
  void Function(int responseBytes)? onProgress,
);

enum CatalogArtifactPhase {
  downloading,
  resumed,
  downloaded,
  verifying,
  decompressing,
  installing,
  indexing,
  validating,
  activating,
  applyingDelta,
  retryPending,
}

typedef CatalogArtifactProgress = void Function(
  CatalogArtifactPhase phase,
  int bytes,
);

typedef CatalogTransferCheckpoint = ({
  int bytes,
  int total,
  String generation,
  String revision,
});

// The delta journal records progress against the verified manifest chain.
typedef CatalogDeltaProgress = ({
  int completedBytes,
  int totalBytes,
  String targetRevision,
});

class CatalogTransferCancelled implements Exception {
  const CatalogTransferCancelled();
}

class CatalogTransferInterrupted implements Exception {
  const CatalogTransferInterrupted();
}

class CatalogStorageFull implements Exception {
  const CatalogStorageFull();
}

abstract interface class CatalogPreparedArtifact {
  Stream<Map<String, dynamic>> records();
  Future<void> checkpoint(CatalogArtifactPhase phase);
  Future<void> discard();
}

class CompactCatalogState {
  const CompactCatalogState({
    required this.generation,
    required this.revision,
    required this.cursor,
    required this.weight,
    required this.priorSum,
    required this.priorCount,
    this.exact = true,
  });

  final String generation, revision, cursor;
  final double weight, priorSum;
  final int priorCount;
  // A paged feed may project data from a revision ahead of its cursor.
  final bool exact;

  static CompactCatalogState? fromSql(Map<String, Object?>? row) {
    if (row == null) return null;
    return CompactCatalogState(
      generation: row['generation'] as String,
      revision: row['revision'] as String,
      cursor: row['cursor'] as String,
      weight: (row['weight'] as num).toDouble(),
      priorSum: (row['prior_sum'] as num).toDouble(),
      priorCount: row['prior_count'] as int,
      exact: row['exact'] == 1,
    );
  }

  factory CompactCatalogState.fromWire(
    Map<String, dynamic> row, {
    bool exact = true,
  }) {
    final prior = row['rating_prior'];
    final generation = row['generation'];
    final revision = row['revision'];
    final cursor = row['cursor'];
    if (row['schema_version'] != 1 ||
        generation is! String ||
        generation.isEmpty ||
        generation.length > 160 ||
        revision is! String ||
        !RegExp(r'^[0-9]{1,20}$').hasMatch(revision) ||
        cursor is! String ||
        cursor.isEmpty ||
        cursor.length > 4096 ||
        prior is! Map) {
      throw const FormatException('Unsupported catalog revision');
    }
    final weight = prior['weight'];
    final sum = prior['sum'];
    final count = prior['count'];
    if (weight is! num ||
        !weight.isFinite ||
        weight < 1 ||
        sum is! num ||
        !sum.isFinite ||
        count is! int ||
        count < 0 ||
        sum < count ||
        sum > count * 5) {
      throw const FormatException('Invalid catalog rating prior');
    }
    return CompactCatalogState(
      generation: generation,
      revision: revision,
      cursor: cursor,
      weight: weight.toDouble(),
      priorSum: sum.toDouble(),
      priorCount: count,
      exact: exact,
    );
  }

  Map<String, Object?> toSql() => {
    'id': 1,
    'generation': generation,
    'revision': revision,
    'cursor': cursor,
    'weight': weight,
    'prior_sum': priorSum,
    'prior_count': priorCount,
    'exact': exact ? 1 : 0,
  };
}

class CatalogSnapshotManifest {
  CatalogSnapshotManifest.fromJson(
    Map<String, dynamic> json, {
    required Uri manifestUri,
    required String expectedGeneration,
    required String headRevision,
  }) : generation = _field<String>(json, 'generation'),
       revision = _field<String>(json, 'revision'),
       cursor = _field<String>(json, 'cursor'),
       file = CatalogSnapshotDescriptor.fromJson(
         _field<Map<String, dynamic>>(json, 'full'),
         manifestUri,
       ),
       _deltas = _readDeltas(json['deltas'], manifestUri, json['revision']) {
    final manifestRevision = BigInt.tryParse(revision);
    final head = BigInt.tryParse(headRevision);
    if (json['schema_version'] != 1 ||
        generation != expectedGeneration ||
        manifestRevision == null ||
        head == null ||
        manifestRevision.isNegative ||
        manifestRevision > head ||
        cursor.isEmpty ||
        cursor.length > 4096) {
      throw const FormatException('Incompatible catalog manifest');
    }
  }

  final String generation, revision, cursor;
  final CatalogSnapshotDescriptor file;
  final List<CatalogSnapshotDelta> _deltas;

  List<CatalogSnapshotDelta> deltaChain(String installedRevision) {
    final start = _deltas.indexWhere(
      (edge) => edge.fromRevision == installedRevision,
    );
    return start < 0 ? const [] : _deltas.sublist(start);
  }

  static List<CatalogSnapshotDelta> _readDeltas(
    Object? entries,
    Uri manifestUri,
    Object? revision,
  ) {
    if (entries is! List || entries.isEmpty || entries.length > 5) {
      return const [];
    }
    try {
      final edges = <CatalogSnapshotDelta>[];
      for (final raw in entries) {
        final entry = Map<String, dynamic>.from(raw as Map);
        final from = entry['from_revision'] as String;
        final to = entry['to_revision'] as String;
        final decimal = RegExp(r'^[0-9]{1,20}$');
        if (!decimal.hasMatch(from) ||
            !decimal.hasMatch(to) ||
            BigInt.parse(from) >= BigInt.parse(to) ||
            (edges.isNotEmpty && edges.last.toRevision != from)) {
          return const [];
        }
        final descriptor = CatalogSnapshotDescriptor.fromJson(
          entry,
          manifestUri,
        );
        if (descriptor.recordCount > CatalogSnapshotDelta.maxRecords) {
          return const [];
        }
        edges.add(CatalogSnapshotDelta(from, to, descriptor));
      }
      return edges.last.toRevision == revision ? edges : const [];
    } catch (_) {
      return const [];
    }
  }

  void verify(CompactCatalogState state) {
    if (state.generation != generation ||
        state.revision != revision ||
        state.cursor != cursor) {
      throw const FormatException('Catalog header and manifest disagree');
    }
  }
}

class CatalogSnapshotDelta {
  const CatalogSnapshotDelta(this.fromRevision, this.toRevision, this.file);

  final String fromRevision, toRevision;
  final CatalogSnapshotDescriptor file;

  static const maxRecords = 10000;
}

class CatalogSnapshotDescriptor {
  CatalogSnapshotDescriptor.fromJson(Map<String, dynamic> json, Uri manifestUri)
    : uri = catalogHttpsUri(
        manifestUri.resolve(_field<String>(json, 'url')).toString(),
      ),
      recordCount = _field<int>(json, 'record_count'),
      placeCount = _field<int>(json, 'place_count'),
      byteCount = _field<int>(json, 'byte_count'),
      governorateIds = _governorates(json),
      sha256 = _field<String>(json, 'sha256').toLowerCase() {
    if (json['compression'] != 'gzip' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256) ||
        byteCount <= 0 ||
        byteCount > maxCompressedBytes ||
        recordCount < 0 ||
        recordCount > maxRecords ||
        placeCount < 0 ||
        placeCount > recordCount ||
        governorateIds.any((id) => id.isEmpty || id.length > 240) ||
        uri.origin != manifestUri.origin) {
      throw const FormatException('Invalid catalog snapshot descriptor');
    }
  }

  final Uri uri;
  final int recordCount, placeCount, byteCount;
  final Set<String> governorateIds;
  final String sha256;

  static const _compressedCeiling = 64 * 1024 * 1024;
  static const _expandedCeiling = 256 * 1024 * 1024;
  static const _recordCeiling = 300000;
  static final maxCompressedBytes = const int.fromEnvironment(
    'DISCOVER_CATALOG_MAX_COMPRESSED_BYTES',
    defaultValue: _compressedCeiling,
  ).clamp(1, _compressedCeiling);
  static final maxExpandedBytes = const int.fromEnvironment(
    'DISCOVER_CATALOG_MAX_EXPANDED_BYTES',
    defaultValue: _expandedCeiling,
  ).clamp(1, _expandedCeiling);
  static final maxRecords = const int.fromEnvironment(
    'DISCOVER_CATALOG_MAX_RECORDS',
    defaultValue: 250000,
  ).clamp(1, _recordCeiling);
  static const maxLineLength = 128 * 1024;
}

Uri catalogHttpsUri(String value) {
  final uri = Uri.parse(value);
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    throw const FormatException('Catalog distribution requires HTTPS');
  }
  return uri;
}

Map<String, dynamic> decodeCatalogLine(String line) {
  if (line.length > CatalogSnapshotDescriptor.maxLineLength) {
    throw const FormatException('Catalog record exceeds size limit');
  }
  final value = jsonDecode(line);
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Catalog record must be a JSON object');
  }
  return value;
}

T _field<T>(Map<String, dynamic> json, String field) {
  final value = json[field];
  if (value is! T) throw FormatException('Invalid catalog $field');
  return value;
}

Set<String> _governorates(Map<String, dynamic> json) {
  final values = _field<List<dynamic>>(json, 'governorate_ids');
  if (values.length > 500 || values.any((value) => value is! String)) {
    throw const FormatException('Invalid catalog governorates');
  }
  return values.cast<String>().toSet();
}
