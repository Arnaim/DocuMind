import 'dart:convert';
import 'package:documind/ai/ai_provider.dart';
import 'package:documind/ai/providers/gemini_provider.dart';
import 'package:documind/ai/providers/openrouter_provider.dart';
import 'package:documind/state/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const request = AiRequest(systemPrompt: 'Ground answers', userPrompt: 'Question');
  test('Gemini sends JSON request and reads final response without thought text', () async {
    final provider = GeminiProvider(client: MockClient((req) async {
      expect(req.url.queryParameters, isEmpty);
      expect(req.headers['x-goog-api-key'], 'fake-key');
      expect(req.url.path, '/v1beta/models/gemini-3.5-flash-lite:generateContent');
      final body = jsonDecode(req.body) as Map;
      expect(body['systemInstruction']['parts'][0]['text'], 'Ground answers');
      return http.Response(jsonEncode({'candidates': [{'content': {'parts': [
        {'thought': true, 'text': 'hidden'}, {'text': 'Answer [S1]'}
      ]}}]}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    final answer = await provider.complete(request, const AiConfig(providerId: 'gemini', model: 'gemini-3.5-flash-lite', apiKey: 'fake-key'));
    expect(answer.text, 'Answer [S1]');
  });

  test('Ollama uses /v1/chat/completions and never receives cloud key', () async {
    final provider = OllamaProvider(client: MockClient((req) async {
      expect(req.url.toString(), 'http://localhost:11434/v1/chat/completions');
      expect(req.headers['Authorization'], isNull);
      return http.Response('{"choices":[{"message":{"content":"ok"}}]}', 200);
    }));
    final answer = await provider.complete(request, const AiConfig(providerId: 'ollama', model: 'llama3.2', baseUrl: 'http://localhost:11434/v1', apiKey: 'old-key'));
    expect(answer.text, 'ok');
  });

  test('provider keys remain separate on switching', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(await SharedPreferences.getInstance());
    await settings.updateAiConfig(const AiConfig(providerId: 'gemini', model: 'test', apiKey: 'gemini-test'));
    expect(settings.savedKeyFor('openrouter'), isNull);
    await settings.updateAiConfig(const AiConfig(providerId: 'openrouter', model: 'test', apiKey: 'router-test'));
    expect(settings.savedKeyFor('gemini'), 'gemini-test');
    await settings.updateAiConfig(const AiConfig(providerId: 'ollama', model: 'test'));
    expect(settings.aiConfig.apiKey, isNull);
    expect(settings.savedKeyFor('openrouter'), 'router-test');
    settings.dispose();
  });
}
