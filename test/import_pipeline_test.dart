import 'dart:io';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:documind/core/constants/doc_formats.dart';
import 'package:documind/core/services/storage_paths.dart';
import 'package:documind/core/errors/app_exceptions.dart';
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
      StoragePaths.useDocumentsDirectoryForTests(Directory('${temp.path}/library'));
      final data = LibraryDatasource();
      final repository = LibraryRepository(data, ParserRegistry.create());
      final doc = await repository.importFile(source.path);
      expect(doc.format, DocFormat.txt);
      expect(doc.filePath, isNot(source.path));
      expect(await File(doc.filePath).readAsString(), await source.readAsString());
      expect(await source.exists(), isTrue);
      await expectLater(repository.importFile(source.path), throwsA(isA<DocuMindException>()));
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
      StoragePaths.useDocumentsDirectoryForTests(null);
      await AppDatabase.close();
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 30)));
  test('imports and indexes real PDF, DOCX and Markdown files', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final temp = await Directory.systemTemp.createTemp('documind-formats-');
    await databaseFactory.setDatabasesPath(temp.path);
    StoragePaths.useDocumentsDirectoryForTests(Directory('${temp.path}/library'));
    try {
      final pdf = PdfDocument();
      pdf.pages.add().graphics.drawString('First page contains an independent sentence.', PdfStandardFont(PdfFontFamily.helvetica, 12));
      pdf.pages.add().graphics.drawString('Second page contains unique searchable information.', PdfStandardFont(PdfFontFamily.helvetica, 12));
      final pdfFile = await File('${temp.path}/Research.PDF').writeAsBytes(await pdf.save());
      pdf.dispose();

      final xml = utf8.encode('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>Word document contains searchable text.</w:t></w:r></w:p></w:body></w:document>');
      final archive = Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml));
      final docx = await File('${temp.path}/Draft.final.docx').writeAsBytes(ZipEncoder().encode(archive));
      final md = await File('${temp.path}/Notes.md').writeAsString('# Research notes\n\nA Markdown document contains searchable text.');
      final data = LibraryDatasource();
      final repository = LibraryRepository(data, ParserRegistry.create());

      for (final file in [pdfFile, docx, md]) {
        final doc = await repository.importFile(file.path);
        await repository.processDocument(doc);
        expect((await data.getDocument(doc.id))!.status, ProcessingStatus.ready);
        final chunks = await data.getChunksForDocument(doc.id);
        expect(chunks, isNotEmpty);
        expect(await data.getChunk(doc.id, chunks.first.id), isNotNull);
        expect((await data.getChunkAt(doc.id, 0))!.id, chunks.first.id);
        if (doc.format == DocFormat.pdf) {
          expect(chunks.where((c) => c.pageNumber == 1).map((c) => c.text).join(), isNot(contains('Second page')));
          expect(chunks.where((c) => c.pageNumber == 2).map((c) => c.text).join(), contains('Second page'));
        }
      }
      expect(await data.documentCount(), 3);
    } finally {
      StoragePaths.useDocumentsDirectoryForTests(null);
      await AppDatabase.close();
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 45)));

}
