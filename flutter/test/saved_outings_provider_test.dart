import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/saved_outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';

class _Repository extends Fake implements SavedOutingsRepository {
  int savedReads = 0;
  int draftReads = 0;

  @override
  Future<Either<Failure, List<SavedOuting>>> getSaved() async {
    savedReads++;
    return const Right<Failure, List<SavedOuting>>([]);
  }

  @override
  Future<Either<Failure, List<OutingDraft>>> getDrafts() async {
    draftReads++;
    return const Right<Failure, List<OutingDraft>>([]);
  }
}

void main() {
  test('startup load can skip drafts already reconciled by AppSync', () async {
    final repository = _Repository();
    final provider = SavedOutingsProvider(repository: repository);

    await provider.load(includeDrafts: false);

    expect(repository.savedReads, 1);
    expect(repository.draftReads, 0);

    await provider.load();

    expect(repository.savedReads, 2);
    expect(repository.draftReads, 1);
  });
}
