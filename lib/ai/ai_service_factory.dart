import 'package:http/http.dart' as http;

import '../data/datasources/library_datasource.dart';
import 'ai_provider.dart';
import 'embedding_service.dart';
import 'providers/gemini_provider.dart';
import 'providers/openrouter_provider.dart';
import 'rag_service.dart';

/// Builds the active AI stack from an [AiConfig]. This is the single place
/// where a provider id becomes a concrete implementation — the rest of the
/// app only ever sees [AiProvider] and [RagService].
class AiServiceFactory {
  final LibraryDatasource _datasource;

  AiServiceFactory(this._datasource);

  AiProvider providerFor(AiConfig config, {http.Client? client}) => switch (config.providerId) {
        'openrouter' => OpenRouterProvider(client: client),
        'ollama' => OllamaProvider(client: client),
        _ => GeminiProvider(client: client),
      };

  /// Builds a RAG service. Returns null when embeddings can't be used (no
  /// key / local provider without an embed model); lexical FTS still works.
  RagService? createRagService(AiConfig config, {http.Client? client}) {
    final provider = providerFor(config, client: client);
    EmbeddingService? embeddings;

    if (config.providerId == 'ollama') {
      // Ollama embeddings via /api/embeddings on the user's host.
      embeddings = EmbeddingService(
        modelId: 'nomic-embed-text',
        embedFn: (text) => provider.embed(text, config),
      );
    } else if (config.apiKey?.isNotEmpty == true) {
      embeddings = EmbeddingService(
        modelId: 'gemini-embedding-001',
        embedFn: (text) => provider.embed(text, config),
      );
    }

    return RagService(
      datasource: _datasource,
      provider: provider,
      embeddings: embeddings,
    );
  }

}
