import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/ai_provider.dart';
import '../../ai/ai_service_factory.dart';
import '../../core/errors/app_exceptions.dart';
import '../../data/datasources/library_datasource.dart';
import '../../core/theme/app_theme.dart';
import '../../state/library_provider.dart';
import '../../state/settings_provider.dart';
import '../widgets/decorations.dart';

/// Settings: AI provider configuration, appearance, privacy explainer and
/// maintenance actions. Everything local; nothing leaves the device except
/// the retrieval context sent to the chosen AI provider.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _modelController = TextEditingController();
  String? _loadedProvider;
  bool _reindexing = false;
  bool _saving = false;
  String? _connectionResult;
  bool _connectionOk = false;

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final config = settings.aiConfig;

    if (_loadedProvider != config.providerId) {
      _loadedProvider = config.providerId;
      _connectionResult = null;
      _apiKeyController.text = config.apiKey ?? '';
      _baseUrlController.text = config.baseUrl ?? '';
      _modelController.text = config.model;
    }

    final c = context.docColors;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _SectionBadge(
            icon: Icons.smart_toy_rounded,
            label: 'AI',
            color: c.lavender,
            background: c.lavenderSoft,
          ),
          Card(
            child: Column(
              children: [
                RadioListTile<String>(
                  value: 'gemini',
                  groupValue: config.providerId,
                  onChanged: _saving ? null : (v) => _switchProvider(context, v),
                  title: const Text('Google Gemini'),
                  subtitle: const Text('Free API tier · requires key'),
                ),
                RadioListTile<String>(
                  value: 'openrouter',
                  groupValue: config.providerId,
                  onChanged: _saving ? null : (v) => _switchProvider(context, v),
                  title: const Text('OpenRouter'),
                  subtitle: const Text('Many models behind one key'),
                ),
                RadioListTile<String>(
                  value: 'ollama',
                  groupValue: config.providerId,
                  onChanged: _saving ? null : (v) => _switchProvider(context, v),
                  title: const Text('Ollama (local)'),
                  subtitle: const Text('Fully offline · advanced setup'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                TextField(
                  controller: _modelController,
                  enabled: !_saving,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Model ID',
                    helperText: 'Choose a preset or enter your own model ID.',
                    helperMaxLines: 2,
                    suffixIcon: PopupMenuButton<String>(
                      tooltip: 'Choose model',
                      enabled: !_saving,
                      icon: const Icon(Icons.arrow_drop_down),
                      onSelected: (m) => setState(() { _modelController.text = m; _connectionResult = null; }),
                      itemBuilder: (_) => _modelsFor(config.providerId)
                          .map((m) => PopupMenuItem(value: m, child: Text(m))).toList(),
                    ),
                  ),
                  onChanged: (_) => setState(() => _connectionResult = null),
                ),
                const SizedBox(height: 14),
                if (config.providerId != 'ollama')
                  TextField(
                    controller: _apiKeyController,
                    enabled: !_saving,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'API key',
                      helperText: 'Stored on this device. Save after editing.',
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) => setState(() => _connectionResult = null),
                  ),
                if (config.providerId == 'ollama')
                  TextField(
                    controller: _baseUrlController,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: 'Ollama server URL',
                      hintText: 'http://192.168.1.20:11434',
                    ),
                    onChanged: (_) => setState(() => _connectionResult = null),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _saveAndTest(settings, test: false),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save AI settings'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _saveAndTest(settings, test: true),
                    icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.network_check),
                    label: const Text('Save & test connection'),
                  ),
                ),
                const SizedBox(height: 6),
                const Text('The connection test sends a short generic prompt only, not your documents. Provider usage limits or charges may apply.'),
                if (_connectionResult != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Card(child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(_connectionOk ? Icons.check_circle_outline : Icons.error_outline, color: _connectionOk ? c.mint : c.danger),
                        const SizedBox(width: 8),
                        Expanded(child: SelectableText(_connectionResult!)),
                      ]),
                    )),
                  ),
              ],
            ),
          ),
          _SectionBadge(
            icon: Icons.palette_rounded,
            label: 'Appearance',
            color: c.pink,
            background: c.pinkSoft,
          ),
          Card(
            child: Column(
              children: [
                for (final mode in ThemeModeSetting.values)
                  RadioListTile<ThemeModeSetting>(
                    value: mode,
                    groupValue: settings.themeMode,
                    onChanged: (m) {
                      if (m != null) settings.setThemeMode(m);
                    },
                    title: Text(switch (mode) {
                      ThemeModeSetting.system => 'Follow system',
                      ThemeModeSetting.light => 'Light',
                      ThemeModeSetting.dark => 'Dark',
                    }),
                  ),
              ],
            ),
          ),
          _SectionBadge(
            icon: Icons.construction_rounded,
            label: 'Library',
            color: c.mint,
            background: c.mintSoft,
          ),
          Card(
            child: ListTile(
              leading: IconBadge(
                icon: Icons.graphic_eq_rounded,
                color: c.mint,
                background: c.mintSoft,
              ),
              title: const Text('Rebuild semantic index'),
              subtitle:
                  const Text('Re-embed all documents with the current provider'),
              onTap: _reindexing ? null : () async {
                final lib = context.read<LibraryProvider>();
                final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Rebuild semantic index?'), content: Text(config.providerId == 'ollama' ? 'Document chunks will be sent to your configured Ollama server.' : 'Document chunks will be sent to the configured cloud provider. This is optional; local keyword search already works.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue'))]));
                if (confirmed != true || !mounted) return;
                setState(() => _reindexing = true);
                try { await lib.reindexEmbeddings(); } finally { if (mounted) setState(() => _reindexing = false); }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Semantic indexing attempt finished. Local search remains available.')),
                  );
                }
              },
            ),
          ),
          _SectionBadge(
            icon: Icons.shield_rounded,
            label: 'Data & Privacy',
            color: c.coral,
            background: c.coralSoft,
          ),
          _PrivacyCard(),
        ],
      ),
    );
  }

  Future<void> _saveAndTest(SettingsProvider settings, {required bool test}) async {
    if (_saving) return;
    final providerId = settings.aiConfig.providerId;
    final model = _modelController.text.trim();
    final key = _apiKeyController.text.trim();
    final baseUrl = _baseUrlController.text.trim();
    if (model.isEmpty || (providerId != 'ollama' && key.isEmpty)) {
      setState(() { _connectionOk = false; _connectionResult = 'Enter a model ID and API key before saving.'; });
      return;
    }
    if (providerId == 'ollama' && baseUrl.isNotEmpty) {
      final uri = Uri.tryParse(baseUrl);
      if (uri == null || !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
        setState(() { _connectionOk = false; _connectionResult = 'Enter a valid HTTP or HTTPS Ollama server URL.'; });
        return;
      }
    }
    final config = AiConfig(providerId: providerId, model: model, apiKey: providerId == 'ollama' ? null : key, baseUrl: providerId == 'ollama' ? baseUrl : null);
    setState(() { _saving = true; _connectionResult = null; });
    try {
      await settings.updateAiConfig(config);
      if (test) {
        final provider = AiServiceFactory(LibraryDatasource()).providerFor(config);
        await provider.complete(const AiRequest(systemPrompt: 'Reply with a short confirmation.', userPrompt: 'Connection test. Reply OK.', maxOutputTokens: 128, temperature: 0), config);
      }
      if (mounted) setState(() {
        _connectionOk = true;
        _connectionResult = test ? 'Connection successful. The selected model returned a response.' : 'Settings saved locally. Test connection to verify the model and key.';
      });
    } on DocuMindException catch (e) {
      if (mounted) setState(() { _connectionOk = false; _connectionResult = e.hint == null ? e.message : '${e.message}\n${e.hint}'; });
    } catch (e) {
      if (mounted) setState(() { _connectionOk = false; _connectionResult = 'Could not save or test settings (${e.runtimeType}). Check your connection and try again.'; });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<String> _modelsFor(String providerId) {
    return switch (providerId) {
      'openrouter' => const [
          'google/gemini-2.0-flash-001',
          'meta-llama/llama-3.3-70b-instruct',
          'anthropic/claude-3.5-haiku',
          'openai/gpt-4o-mini',
          'mistralai/mistral-small-latest',
          'qwen/qwen-2.5-72b-instruct',
        ],
      'ollama' => const [
          'llama3.2',
          'qwen2.5',
          'gemma2',
          'mistral',
          'phi3.5',
        ],
      _ => const [
          'gemini-3.5-flash-lite',
          'gemini-3.8-flash',
        ],
    };
  }

  void _switchProvider(BuildContext context, String? providerId) {
    if (providerId == null) return;
    final settings = context.read<SettingsProvider>();
    if (providerId == settings.aiConfig.providerId) return;
    final model = switch (providerId) {
      'openrouter' => 'google/gemini-2.0-flash-001',
      'ollama' => 'llama3.2',
      _ => 'gemini-3.5-flash-lite',
    };
    settings.updateAiConfig(AiConfig(
      providerId: providerId,
      model: model,
      apiKey: providerId == 'ollama' ? null : settings.savedKeyFor(providerId),
      baseUrl: null,
    ));
  }
}

/// Settings section header with a colored icon badge.
class _SectionBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  const _SectionBadge({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      child: Row(
        children: [
          IconBadge(icon: icon, color: color, background: background, size: 17),
          const SizedBox(width: 10),
          Text(label, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.docColors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.shield_rounded, color: c.coral),
              const SizedBox(width: 8),
              Text('Where your data lives', style: theme.textTheme.titleSmall),
            ]),
            const SizedBox(height: 10),
            const Text(
              '• Documents are copied into the app\'s private storage on this device; the original stays wherever you imported it from.\n'
              '• Extracted text, the search index and metadata live in a local SQLite database — never uploaded.\n'
              '• Conversations are stored locally and can be deleted at any time.\n\n'
              'When you ask the AI a question:\n'
              '• Your question and the few most relevant retrieved passages are sent to the active AI provider.\n'
              '• Whole documents are never uploaded; only the context needed to answer.\n'
              '• Vector search is local. Explicitly rebuilding semantic embeddings may send document chunks to your configured cloud provider.\n\n'
              'To stop sharing any text with a cloud provider, switch to Ollama (local) or avoid cloud AI requests and semantic indexing.',
              style: TextStyle(height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}
