import 'dart:io';

Future<int> catalogFilesBytes(String path) async {
  var total = 0;
  for (final suffix in ['', '-wal', '-shm', '-journal']) {
    final stat = await File(path + suffix).stat();
    if (stat.type == FileSystemEntityType.file) total += stat.size;
  }
  return total;
}
