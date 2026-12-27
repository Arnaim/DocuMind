import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/library_provider.dart';

/// Shared import entry point for Home and Library. No cloud upload is needed.
Future<void> pickAndImportDocuments(BuildContext context) async {
  final library = context.read<LibraryProvider>();
  if (library.importing) return;
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'txt', 'md', 'docx'],
      allowMultiple: true,
      withData: false,
    );
    if (result == null || !context.mounted) return;
    final paths = result.paths.whereType<String>().toList();
    if (paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No local file path was provided. Save the document to your device first.')),
      );
      return;
    }
    final count = await library.importPickedFiles(paths);
    if (!context.mounted) return;
    final error = library.importError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text([
        if (count > 0) 'Queued $count document(s) for local indexing.',
        if (error != null) error,
        if (count == 0 && error == null) 'No documents were imported.',
      ].join('\n')), duration: const Duration(seconds: 6)),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open or import the file. Check file access and try again.')),
    );
  }
}
