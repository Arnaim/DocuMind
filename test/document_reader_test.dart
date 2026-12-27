import 'package:documind/core/constants/doc_formats.dart';
import 'package:documind/core/theme/app_theme.dart';
import 'package:documind/data/datasources/library_datasource.dart';
import 'package:documind/data/models/models.dart';
import 'package:documind/data/parsers/parser_registry.dart';
import 'package:documind/data/repositories/library_repository.dart';
import 'package:documind/features/documents/document_reader_screen.dart';
import 'package:documind/state/library_provider.dart';
import 'package:documind/state/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReaderData extends LibraryDatasource {
  final doc = Document(
    id: 'sample', title: 'Reader sample', fileName: 'sample.pdf',
    filePath: '/unused', format: DocFormat.pdf, fileSizeBytes: 50,
    importedAt: DateTime(2026), modifiedAt: DateTime(2026), status: ProcessingStatus.ready,
  );
  final passages = [
    const Chunk(id: 'p0', documentId: 'sample', text: 'First searchable passage', pageNumber: 1, position: 0),
    const Chunk(id: 'p1', documentId: 'sample', text: 'Second searchable passage', pageNumber: 2, position: 1),
  ];
  @override
  Future<Document?> getDocument(String id) async => id == doc.id ? doc : null;
  @override
  Future<int> chunkCountForDocument(String documentId) async => passages.length;
  @override
  Future<Chunk?> getChunkAt(String documentId, int index) async => passages[index];
  @override
  Future<Chunk?> getChunk(String documentId, String chunkId) async =>
      passages.where((c) => c.id == chunkId).firstOrNull;
}

void main() {
  testWidgets('citation opens the requested passage and supports narrow-screen navigation', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(await SharedPreferences.getInstance());
    final data = ReaderData();
    final library = LibraryProvider(repository: LibraryRepository(data, ParserRegistry.create()), datasource: data, settings: settings);
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: library,
      child: MaterialApp(theme: AppTheme.light(), home: const DocumentReaderScreen(documentId: 'sample', initialChunkId: 'p1')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Second searchable passage'), findsOneWidget);
    expect(find.text('PDF page 2'), findsOneWidget);
    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('First searchable passage'), findsOneWidget);
    expect(find.text('PDF page 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
