import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/doc_formats.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../state/library_provider.dart';

/// A bounded, offline view of indexed passages, not a PDF layout renderer.
class DocumentReaderScreen extends StatefulWidget {
  final String documentId;
  final String? initialChunkId;
  const DocumentReaderScreen({super.key, required this.documentId, this.initialChunkId});

  @override
  State<DocumentReaderScreen> createState() => _DocumentReaderScreenState();
}

class _DocumentReaderScreenState extends State<DocumentReaderScreen> {
  Document? _document;
  Chunk? _chunk;
  int _count = 0;
  int _index = 0;
  bool _loading = true;
  String? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load(0, initial: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load(int index, {bool initial = false}) async {
    final library = context.read<LibraryProvider>();
    setState(() { _loading = true; _error = null; });
    try {
      final doc = await library.getDocument(widget.documentId);
      if (doc == null || doc.status != ProcessingStatus.ready) {
        throw StateError('Document not ready');
      }
      final count = await library.chunkCount(doc.id);
      if (count == 0) throw StateError('No indexed passages');
      Chunk? chunk;
      if (initial && widget.initialChunkId != null) {
        chunk = await library.getChunk(doc.id, widget.initialChunkId!);
        if (chunk == null) throw StateError('Passage no longer available');
        index = chunk.position;
      }
      index = index.clamp(0, count - 1);
      chunk ??= await library.getChunkAt(doc.id, index);
      if (chunk == null) throw StateError('Passage unavailable');
      if (!mounted) return;
      setState(() { _document = doc; _count = count; _index = index; _chunk = chunk; });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (mounted) setState(() { _error = 'This indexed passage is unavailable. The document may have been deleted or re-indexed.'; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.docColors;
    final chunk = _chunk;
    final pdf = _document?.format == DocFormat.pdf;
    return Scaffold(
      appBar: AppBar(title: Text(_document?.title ?? 'Read document')),
      body: _loading ? const Center(child: CircularProgressIndicator())
          : _error != null || chunk == null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error ?? 'No text available.')))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.all(20),
                      children: [
                        Text(pdf ? 'PDF page ${chunk.pageNumber}' : 'Indexed text', style: theme.textTheme.labelLarge?.copyWith(color: colors.coral)),
                        const SizedBox(height: 6),
                        Text('Passage ${_index + 1} of $_count', style: theme.textTheme.headlineSmall),
                        if (chunk.section != null) ...[
                          const SizedBox(height: 8),
                          Text(chunk.section!, style: theme.textTheme.titleMedium),
                        ],
                        const SizedBox(height: 12),
                        Text('Extracted text may differ from the original layout. Adjacent passages may overlap.', style: theme.textTheme.bodySmall),
                        const Divider(height: 28),
                        SelectableText(chunk.text, style: theme.textTheme.bodyLarge?.copyWith(height: 1.7)),
                      ],
                    ),
                  ),
                ),
      bottomNavigationBar: SafeArea(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton.icon(onPressed: !_loading && _index > 0 ? () => _load(_index - 1) : null, icon: const Icon(Icons.chevron_left), label: const Text('Previous')),
            Flexible(child: Text(_count == 0 ? '—' : '${_index + 1}/$_count', textAlign: TextAlign.center)),
            OutlinedButton.icon(onPressed: !_loading && _index + 1 < _count ? () => _load(_index + 1) : null, icon: const Icon(Icons.chevron_right), label: const Text('Next')),
          ],
        ),
      )),
    );
  }
}
