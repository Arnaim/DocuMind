import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exceptions.dart';
import '../ai_provider.dart';

/// Google Gemini provider (generativelanguage.googleapis.com).
///
/// Free-tier friendly. The API key is supplied by the user at runtime and kept
/// in local settings — it is never compiled into the app binary (see README
/// security notes).
class GeminiProvider implements AiProvider {
  static const _endpoint = 'https://generativelanguage.googleapis.com/v1beta/models';

  final http.Client _client;
  GeminiProvider({http.Client? client}) : _client = client ?? http.Client();

  @override
  String get id => 'gemini';
  @override
  String get displayName => 'Google Gemini';
  @override
  AiProviderKind get kind => AiProviderKind.cloud;

  @override
  List<String> get availableModels => const [
        'gemini-3.5-flash-lite',
        'gemini-3.8-flash',
      ];

  @override
  bool get isConfigured => true; // key checked per-call via statusLabel

  @override
  String statusLabel(AiConfig config) =>
      (config.apiKey == null || config.apiKey!.trim().isEmpty)
          ? 'API key required'
          : 'Ready';

  @override
  Future<AiResponse> complete(AiRequest request, AiConfig config) async {
    final key = config.apiKey?.trim();
    if (key == null || key.isEmpty) {
      throw AiProviderException(
        'No Gemini API key configured.',
        hint: 'Open Settings → AI Provider and add a free key from Google AI Studio.',
      );
    }

    final model = config.model.trim().replaceFirst(RegExp(r'^models/'), '');
    if (!RegExp(r'^[a-zA-Z0-9._-]+
    final body = jsonEncode({
      'systemInstruction': {'parts': [{'text': request.systemPrompt}]},
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': request.userPrompt}
          ]
        }
      ],
      'generationConfig': {
        'temperature': request.temperature,
        'maxOutputTokens': request.maxOutputTokens,
      },
    });

    try {
      final response = await _client
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
            body: body,
          )
          .timeout(AppConstants.aiRequestTimeout);

      if (response.statusCode != 200) {
        throw httpErrorToAiException(response.statusCode, 'Gemini',
            body: response.body);
      }

      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final candidates = json['candidates'] as List?;
      final parts = candidates == null || candidates.isEmpty ? null : ((candidates.first as Map)['content'] as Map?)?['parts'] as List?;
      final text = parts?.whereType<Map>().where((p) => p['thought'] != true).map((p) => p['text']).whereType<String>().join();
      final finishReason = candidates == null || candidates.isEmpty ? null : (candidates.first as Map)['finishReason'];
      final blockReason = (json['promptFeedback'] as Map?)?['blockReason'];
      if (text == null || text.trim().isEmpty) {
        throw AiProviderException(
          'Gemini returned an empty response.',
          hint: blockReason != null ? 'The provider blocked this prompt.' : finishReason == 'MAX_TOKENS' ? 'The output token limit was reached. Try a smaller question.' : 'Check model availability using Test connection in Settings.',
        );
      }
      return AiResponse(text: text.trim());
    } on TimeoutException {
      throw AiProviderException(
        'Gemini did not respond in time.',
        hint: 'Try a shorter question or reduce the number of documents in scope.',
      );
    } on DocuMindException {
      rethrow;
    } catch (e) {
      throw mapAiError(e, providerName: 'Gemini');
    }
  }

  @override
  Future<List<double>?> embed(String text, AiConfig config) async {
    final key = config.apiKey?.trim();
    if (key == null || key.isEmpty) return null;

    final url =
        '$_endpoint/${config.model.contains('embedding') ? config.model : 'gemini-embedding-001'}:embedContent';
    try {
      final response = await _client
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
            body: jsonEncode({
              'model':
                  'models/${config.model.contains('embedding') ? config.model : 'gemini-embedding-001'}',
              'content': {
                'parts': [
                  {'text': text.length > 8000 ? text.substring(0, 8000) : text}
                ]
              },
            }),
          )
          .timeout(AppConstants.aiRequestTimeout);

      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, Object?>;
      final values = ((json['embedding'] as Map?)?['values'] as List?) ?? const [];
      return values.map((v) => (v as num).toDouble()).toList();
    } catch (_) {
      return null;
    }
  }

}
).hasMatch(model)) {
      throw AiProviderException('Invalid Gemini model ID.', hint: 'Use a model ID such as gemini-3.5-flash-lite.');
    }
    final url = '$_endpoint/$model:generateContent';
    final body = jsonEncode({
      'systemInstruction': {'parts': [{'text': request.systemPrompt}]},
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': request.userPrompt}
          ]
        }
      ],
      'generationConfig': {
        'temperature': request.temperature,
        'maxOutputTokens': request.maxOutputTokens,
      },
    });

    try {
      final response = await _client
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
            body: body,
          )
          .timeout(AppConstants.aiRequestTimeout);

      if (response.statusCode != 200) {
        throw httpErrorToAiException(response.statusCode, 'Gemini',
            body: response.body);
      }

      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final candidates = json['candidates'] as List?;
      final parts = candidates == null || candidates.isEmpty ? null : ((candidates.first as Map)['content'] as Map?)?['parts'] as List?;
      final text = parts?.whereType<Map>().where((p) => p['thought'] != true).map((p) => p['text']).whereType<String>().join();
      if (text == null || text.trim().isEmpty) {
        throw AiProviderException(
          'Gemini returned an empty response.',
          hint: 'The prompt may have been filtered by safety settings. Try rephrasing.',
        );
      }
      return AiResponse(text: text.trim());
    } on TimeoutException {
      throw AiProviderException(
        'Gemini did not respond in time.',
        hint: 'Try a shorter question or reduce the number of documents in scope.',
      );
    } on DocuMindException {
      rethrow;
    } catch (e) {
      throw mapAiError(e, providerName: 'Gemini');
    }
  }

  @override
  Future<List<double>?> embed(String text, AiConfig config) async {
    final key = config.apiKey?.trim();
    if (key == null || key.isEmpty) return null;

    final url =
        '$_endpoint/${config.model.contains('embedding') ? config.model : 'gemini-embedding-001'}:embedContent';
    try {
      final response = await _client
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
            body: jsonEncode({
              'model':
                  'models/${config.model.contains('embedding') ? config.model : 'gemini-embedding-001'}',
              'content': {
                'parts': [
                  {'text': text.length > 8000 ? text.substring(0, 8000) : text}
                ]
              },
            }),
          )
          .timeout(AppConstants.aiRequestTimeout);

      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, Object?>;
      final values = ((json['embedding'] as Map?)?['values'] as List?) ?? const [];
      return values.map((v) => (v as num).toDouble()).toList();
    } catch (_) {
      return null;
    }
  }

}
