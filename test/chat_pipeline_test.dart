import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:documind/ai/ai_provider.dart';
import 'package:documind/ai/providers/gemini_provider.dart';
import 'package:documind/ai/rag_service.dart';
import 'package:documind/core/services/storage_paths.dart';
import 'package:documind/data/datasources/app_database.dart';
import 'package:documind/data/datasources/chat_datasource.dart';
import 'package:documind/data/datasources/library_datasource.dart';
import 'package:documind/data/models/models.dart';
import 'package:documind/data/parsers/parser_registry.dart';
import 'package:documind/data/repositories/library_repository.dart';
import 'package:documind/state/chat_provider.dart';
import 'package:documind/state/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('chat handles empty library and saves grounded answer after real import', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final temp = await Directory.systemTemp.createTemp('documind-chat-');
    await databaseFactory.setDatabasesPath(temp.path);
    StoragePaths.useDocumentsDirectoryForTests(Directory('${temp.path}/library'));
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(await SharedPreferences.getInstance());
    await settings.updateAiConfig(const AiConfig(providerId: 'gemini', model: 'test-model', apiKey: 'fake-key'));
    final data = LibraryDatasource();
    final history = ChatDatasource();
    var calls = 0;
    Completer<void>? requestStarted;
    Completer<http.Response>? heldResponse;
    final provider = GeminiProvider(client: MockClient((req) async {
      calls++;
      expect(req.headers['x-goog-api-key'], 'fake-key');
      expect(req.body, contains('Independent synthetic research finding'));
      requestStarted?.complete();
      if (heldResponse != null) return heldResponse!.future;
      return http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': 'A research finding. [S1]'}]}}]}), 200);
    }));
    final chat = ChatProvider(chatDatasource: history, libraryDatasource: data, settings: settings,
        undoDelay: Duration.zero,
        ragBuilder: (_) => RagService(datasource: data, provider: provider));
    try {
      final undo = chat.send('Accidental send');
      expect(chat.canCancel, isTrue);
      chat.cancelSend();
      await undo;
      expect(chat.notice, contains('No AI request'));
      expect(chat.messages, isEmpty);
      expect(calls, 0);
      await chat.send('Summarize my library');
      expect(chat.lastError, isNull);
      expect(chat.messages.last.content, contains('no ready documents'));
      expect(calls, 0);
      final source = await File('${temp.path}/sample.txt').writeAsString('Independent synthetic research finding. This is a test document.');
      final repo = LibraryRepository(data, ParserRegistry.create());
      final doc = await repo.importFile(source.path);
      await repo.processDocument(doc);
      await chat.startNewConversation();
      await chat.send('Summarize my library');
      expect(chat.lastError, isNull, reason: chat.lastError);
      expect(calls, 1);
      expect(chat.messages.last.role, MessageRole.assistant);
      expect(chat.messages.last.citations.first.documentId, doc.id);
      expect((await history.listMessages(chat.activeConversation!.id)).length, 2);

      requestStarted = Completer<void>();
      heldResponse = Completer<http.Response>();
      final pending = chat.send('Summarize my library');
      await requestStarted!.future;
      expect(chat.canCancel, isTrue);
      chat.cancelSend();
      await pending;
      expect(chat.sending, isFalse);
      expect(chat.notice, contains('cancelled'));
      expect(chat.lastError, isNull);
      expect(chat.messages.length, 2);
      expect((await history.listMessages(chat.activeConversation!.id)).length, 2);
      heldResponse!.complete(http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': 'Late answer [S1]'}]}}]}), 200));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(chat.messages.length, 2);
      expect(calls, 2);
    } finally {
      chat.dispose();
      settings.dispose();
      StoragePaths.useDocumentsDirectoryForTests(null);
      await AppDatabase.close();
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 45)));
}
