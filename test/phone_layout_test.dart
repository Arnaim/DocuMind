import 'package:documind/core/theme/app_theme.dart';
import 'package:documind/data/datasources/chat_datasource.dart';
import 'package:documind/data/datasources/library_datasource.dart';
import 'package:documind/data/models/models.dart';
import 'package:documind/data/parsers/parser_registry.dart';
import 'package:documind/data/repositories/library_repository.dart';
import 'package:documind/features/app_shell.dart';
import 'package:documind/features/search/search_screen.dart';
import 'package:documind/features/chat/chat_screen.dart';
import 'package:documind/state/chat_provider.dart';
import 'package:documind/state/home_provider.dart';
import 'package:documind/state/library_provider.dart';
import 'package:documind/state/search_provider.dart';
import 'package:documind/state/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EmptyLibrary extends LibraryDatasource {
  @override
  Future<void> markInterruptedImports() async {}
  @override
  Future<List<Document>> listDocuments({String? query, bool? favoritesOnly, String? collectionId, ProcessingStatus? status, DocumentSort sort = DocumentSort.recent}) async => [];
  @override
  Future<List<Collection>> listCollections() async => [];
  @override
  Future<Map<String, int>> collectionSizes() async => {};
  @override
  Future<int> documentCount() async => 0;
  @override
  Future<List<Document>> recentDocuments(int limit) async => [];
  @override
  Future<List<Document>> favoriteDocuments() async => [];
}

class EmptyHistory extends ChatDatasource {
  @override
  Future<int> messageCount() async => 0;
  @override
  Future<List<Conversation>> listConversations({int limit = 50}) async => [];
}

void main() {
  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('phone-width screens have no overflow and one import action at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider(await SharedPreferences.getInstance());
      final data = EmptyLibrary();
      final history = EmptyHistory();
      final library = LibraryProvider(repository: LibraryRepository(data, ParserRegistry.create()), datasource: data, settings: settings);
      final home = HomeProvider(library: data, chat: history);
      final chat = ChatProvider(chatDatasource: history, libraryDatasource: data, settings: settings);
      final search = SearchProvider();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: home),
          ChangeNotifierProvider.value(value: chat),
          ChangeNotifierProvider.value(value: search),
        ],
        child: MaterialApp(theme: AppTheme.dark(), home: const AppShell()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('documents'), findsOneWidget);
      await tester.tap(find.text('Search').first);
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask AI'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Library').last);
      await tester.pumpAndSettle();
      expect(find.text('Add documents'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      search.dispose(); chat.dispose(); home.dispose(); library.dispose(); settings.dispose();
    });
  }
}
