import 'dart:io';

Stream<List<int>> readIosCatalogTransfer(String path, int offset) =>
    File(path).openRead(offset);
