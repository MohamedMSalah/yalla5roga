import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

class OfflinePlacesProvider extends ChangeNotifier {
  OfflinePlacesProvider(this.catalog);
  final RegionalCatalog catalog;
  OfflineCatalog? data;
  bool busy = false, failed = false, _disposed = false;

  Future<void> refresh() => _run(() async {
    data = await catalog.offlineCatalog();
    if (!_disposed) notifyListeners();
    data = await catalog.offlineCatalog(refresh: true);
  });

  Future<void> download(String id) => _run(() => catalog.downloadRegion(id));
  Future<void> remove(String? id) => _run(() => catalog.removeRegion(id));

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    failed = false;
    notifyListeners();
    try {
      await action();
      data = await catalog.offlineCatalog();
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
