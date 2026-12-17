import 'dart:convert';

enum CatalogArtifactPhase {
  decompressing,
  installing,
  indexing,
  validating,
  activating,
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

Map<String, dynamic> decodeCatalogLine(String line) {
  if (line.length > 128 * 1024) {
    throw const FormatException('Catalog record exceeds size limit');
  }
  final value = jsonDecode(line);
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Catalog record must be a JSON object');
  }
  return value;
}
