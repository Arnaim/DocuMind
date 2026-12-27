import 'dart:io';

import 'package:documind/core/constants/doc_formats.dart';
import 'package:documind/data/datasources/app_database.dart';
import 'package:documind/data/datasources/lexical_fallback.dart';
import 'package:documind/data/datasources/library_datasource.dart';
import 'package:documind/data/models/models.dart';
import 'package:documind/data/parsers/parser_registry.dart';
import 'package:documind/data/repositories/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('disk database and real long text indexing complete locally', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final temp = await Directory.systemTemp.createTemp('documind-index-');
    await databaseFactory.setDatabasesPath(temp.path);
    try {
      final databases = await Future.wait([AppDatabase.open(), AppDatabase.open()]);
      expect(identical(databases.first, databases.last), isTrue);
      final source = await File('${temp.path}/sample.txt').writeAsString(
        'hello document ' * 500 + 'unique final marker',
      );
      final now = DateTime.now();
      final doc = Document(
        id: 'sample', title: 'Sample', fileName: 'sample.txt',
        filePath: source.path, format: DocFormat.txt,
        fileSizeBytes: await source.length(), importedAt: now, modifiedAt: now,
      );
      final data = LibraryDatasource();
      await data.insertDocument(doc);
      final repository = LibraryRepository(data, ParserRegistry.create());
      await repository.processDocument(doc);
      expect((await data.getDocument(doc.id))!.status, ProcessingStatus.ready);
      final chunks = await data.getChunksForDocument(doc.id);
      expect(chunks.length, greaterThan(1));
      expect(chunks.last.text, contains('unique final marker'));
      expect(chunks.map((c) => c.position), orderedEquals(List.generate(chunks.length, (i) => i)));
      final matches = await fallbackLexicalRows(databases.first, 'unique final');
      expect(matches, isNotEmpty);
      expect(await fallbackLexicalRows(databases.first, 'unique', documentIds: {'other'}), isEmpty);
      if (await AppDatabase.hasFts5(databases.first)) {
        final indexed = await databases.first.rawQuery(
          'SELECT rowid FROM chunks_fts WHERE chunks_fts MATCH ?', ['unique']);
        expect(indexed, isNotEmpty);
      }
    } finally {
      await AppDatabase.close();
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 30)));
}
