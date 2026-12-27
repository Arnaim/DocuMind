import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../ai/ai_provider.dart';
import '../ai/ai_service_factory.dart';
import '../ai/rag_service.dart';
import '../core/errors/app_exceptions.dart';
import '../data/datasources/chat_datasource.dart';
import '../data/datasources/library_datasource.dart';
import '../data/models/models.dart';
import '../state/settings_provider.dart';

/// Which documents an AI request searches.
class ChatScope {
  final String label;
  final List<String> documentIds;
  final bool entireLibrary;

  const ChatScope._(this.label, this.documentIds, this.entireLibrary);

  const ChatScope.library() : this._('Entire library', const [], true);
  const ChatScope.documents(String title, List<String> ids)
      : this._(title, ids, false);

  static ChatScope single(Document doc) =>
      ChatScope.documents(doc.title, [doc.id]);

  RagScope toRagScope() => entireLibrary
      ? const RagScope.library()
      : RagScope.documents(documentIds);
}

/// State for the AI chat surface: conversation list, active conversation,
/// messages, streaming-ish loading and errors.
class ChatProvider extends ChangeNotifier {
  final ChatDatasource _chatDatasource;
  final LibraryDatasource _libraryDatasource;
  final SettingsProvider _settings;
  final RagService Function(AiConfig)? _ragBuilder;
  final _uuid = const Uuid();

  List<Conversation> _conversations = [];
  Conversation? _activeConversation;
  List<Message> _messages = [];
  bool _sending = false;
  Completer<void>? _cancel;
  http.Client? _requestClient;
  bool _finishing = false;
  bool _disposed = false;
  bool get canCancel => _sending && !_finishing && !(_cancel?.isCompleted ?? true);
  String? _notice;
  String? get notice => _notice;
  final Duration undoDelay;
  String? _lastError;
  ChatScope _scope = const ChatScope.library();

  ChatProvider({
    required ChatDatasource chatDatasource,
    required LibraryDatasource libraryDatasource,
    required SettingsProvider settings,
    RagService Function(AiConfig)? ragBuilder,
    this.undoDelay = const Duration(seconds: 2),
  })  : _chatDatasource = chatDatasource,
        _libraryDatasource = libraryDatasource,
        _settings = settings,
        _ragBuilder = ragBuilder;

  List<Conversation> get conversations => _conversations;
  Conversation? get activeConversation => _activeConversation;
  List<Message> get messages => _messages;
  bool get sending => _sending;
  String? get lastError => _lastError;
  ChatScope get scope => _scope;

  Future<void> refreshConversations() async {
    try { _conversations = await _chatDatasource.listConversations(); } catch (_) { _lastError = 'Could not load conversation history.'; }
    notifyListeners();
  }

  Future<bool> openConversationById(String id) async {
    if (_sending) return false;
    try {
      final conversation = await _chatDatasource.getConversation(id);
      if (conversation == null || _sending) return false;
      await openConversation(conversation);
      return _activeConversation?.id == id;
    } catch (_) { return false; }
  }

  void setScope(ChatScope scope) {
    if (_sending) return;
    _activeConversation = null;
    _messages = [];
    _lastError = null;
    _notice = null;
    _scope = scope;
    notifyListeners();
  }

  Future<void> openConversation(Conversation conversation) async {
    if (_sending) return;
    final messages = await _chatDatasource.listMessages(conversation.id);
    if (_sending) return;
    _activeConversation = conversation;
    _messages = messages;
    if (conversation.documentIds.isNotEmpty) {
      _scope = ChatScope.documents(conversation.title, conversation.documentIds);
    } else {
      _scope = const ChatScope.library();
    }
    _lastError = null;
    _notice = null;
    notifyListeners();
  }

  Future<void> startNewConversation() async {
    if (_sending) return;
    _activeConversation = null;
    _messages = [];
    _lastError = null;
    _notice = null;
    notifyListeners();
  }

  void cancelSend() {
    if (!canCancel) return;
    _cancel!.complete();
    _requestClient?.close();
    _requestClient = null;
    notifyListeners();
  }

  void clearNotice() {
    _notice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_cancel != null && !_cancel!.isCompleted) _cancel!.complete();
    _requestClient?.close();
    super.dispose();
  }

  /// Sends a question through the RAG pipeline and stores both turns.
  Future<void> send(String text, {AiTask task = AiTask.questionAnswering}) async {
    final question = text.trim();
    if (question.isEmpty || _sending) return;
    if (!_scope.entireLibrary && _scope.documentIds.isEmpty) {
      _lastError = 'The selected collection is empty. Add documents before asking questions.';
      notifyListeners();
      return;
    }

    _lastError = null;
    _notice = null;
    final cancel = Completer<void>();
    _cancel = cancel;
    _finishing = false;
    final normalized = question.toLowerCase();
    if (task == AiTask.questionAnswering && (normalized.startsWith('summarize') || normalized.startsWith('summarise') || normalized.startsWith('give me a summary'))) task = AiTask.summarization;
    var stage = 'saving the question';
    String? pendingMessageId;
    String? createdConversationId;
    _sending = true;
    notifyListeners();
    try {
    // A short undo window prevents accidental taps from using provider quota.
    await Future.any<void>([Future<void>.delayed(undoDelay), cancel.future]);
    if (cancel.isCompleted) {
      _notice = 'Message cancelled before sending. No AI request was made.';
      return;
    }
    final requestScope = _scope;
    // Create or reuse the conversation.
    var conversation = _activeConversation;
    if (conversation == null) {
      conversation = Conversation(
        id: _uuid.v4(),
        title: question.length > 60 ? '${question.substring(0, 60)}…' : question,
        documentIds: _scope.entireLibrary ? [] : _scope.documentIds,
        collectionIds: const [],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _chatDatasource.createConversation(conversation);
      createdConversationId = conversation.id;
      _activeConversation = conversation;
    }

    // Persist + show the user's message immediately.
    final userMessage = Message(
      id: _uuid.v4(),
      conversationId: conversation.id,
      role: MessageRole.user,
      content: question,
      createdAt: DateTime.now(),
    );
    await _chatDatasource.insertMessage(userMessage);
    pendingMessageId = userMessage.id;
    _messages = [..._messages, userMessage];
    if (!_disposed) notifyListeners();

      if (cancel.isCompleted) {
        _notice = 'Message cancelled. No AI request was made.';
        return;
      }
      stage = 'reading indexed documents and contacting the provider';
      final config = _settings.aiConfig;
      final factory = AiServiceFactory(_libraryDatasource);
      final client = http.Client();
      _requestClient = client;
      final rag = _ragBuilder?.call(config) ?? factory.createRagService(config, client: client);
      if (rag == null) {
        throw AiProviderException(
          'The AI provider is not configured.',
          hint: 'Open Settings → AI Provider to add a key or a local server.',
        );
      }

      // Give the model brief conversation context (last few turns).
      final history = _messages
          .where((m) => m.id != userMessage.id)
          .where((m) => m.role == MessageRole.user || m.role == MessageRole.assistant)
          .toList()
          .reversed
          .take(4)
          .toList()
          .reversed
          .map((m) => '${m.role == MessageRole.user ? 'User' : 'Assistant'}: ${m.content}')
          .toList();

      final answer = await Future.any<RagAnswer?>([rag.answer(
        question: question,
        scope: requestScope.toRagScope(),
        config: config,
        task: task,
        conversationContext: history,
        isCancelled: () => cancel.isCompleted,
      ), cancel.future.then<RagAnswer?>((_) => null)]);
      if (cancel.isCompleted || answer == null) {
        _notice = 'Request cancelled. The provider may already have counted usage.';
        return;
      }
      _finishing = true;
      notifyListeners();

      stage = 'saving the answer';
      final assistantMessage = Message(
        id: _uuid.v4(),
        conversationId: conversation.id,
        role: MessageRole.assistant,
        content: answer.answer,
        citations: answer.citations,
        createdAt: DateTime.now(),
      );
      await _chatDatasource.insertMessage(assistantMessage);

      conversation = Conversation(
        id: conversation.id,
        title: conversation.title,
        documentIds: conversation.documentIds,
        collectionIds: conversation.collectionIds,
        createdAt: conversation.createdAt,
        updatedAt: DateTime.now(),
      );
      await _chatDatasource.updateConversation(conversation);

      _activeConversation = conversation;
      _messages = [..._messages, assistantMessage];
      _conversations = await _chatDatasource.listConversations();
    } on DocuMindException catch (e) {
      if (cancel.isCompleted) { _notice = 'Request cancelled. The provider may already have counted usage.'; } else { _lastError = e.hint == null ? e.message : '${e.message}\n${e.hint}'; }
    } catch (e) {
      if (cancel.isCompleted) { _notice = 'Request cancelled. The provider may already have counted usage.'; return; }
      // Never log document text, prompt bodies or credentials.
      debugPrint('DocuMind chat failure at $stage: ${e.runtimeType}');
      _lastError = 'Could not finish $stage (${e.runtimeType}). Open Settings and test the AI connection; if it succeeds, re-process the document and retry.';
    } finally {
      _requestClient?.close();
      _requestClient = null;
      if (cancel.isCompleted) {
        try {
          if (pendingMessageId != null) {
            await _chatDatasource.deleteMessage(pendingMessageId);
            _messages = _messages.where((m) => m.id != pendingMessageId).toList();
          }
          if (createdConversationId != null && _messages.isEmpty) {
            await _chatDatasource.deleteConversation(createdConversationId);
            _activeConversation = null;
          }
          if (pendingMessageId != null || createdConversationId != null) {
            _conversations = await _chatDatasource.listConversations();
          }
        } catch (_) {
          _notice = 'Request cancelled, but the saved question could not be removed.';
        }
      }
      _cancel = null;
      _finishing = false;
      _sending = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> deleteConversation(String id) async {
    if (_sending) return;
    await _chatDatasource.deleteConversation(id);
    if (_activeConversation?.id == id) {
      _activeConversation = null;
      _messages = [];
    }
    await refreshConversations();
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }
}
