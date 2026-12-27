import 'package:sqflite/sqflite.dart';

/// Compatible local retrieval when the system SQLite lacks FTS5.
/// Bound parameters keep search text out of SQL syntax.
Future<List<Map<String, Object?>>> fallbackLexicalRows(
  Database db,
  String query, {
  int limit = 50,
  Set<String>? documentIds,
}) async {
  final terms = query.trim().split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty).take(12).toList();
  if (terms.isEmpty || documentIds?.isEmpty == true) return [];
  final clauses = List.filled(terms.length, 'instr(lower(c.text), lower(?)) > 0');
  final args = <Object?>[...terms];
  var scope = '';
  if (documentIds != null) {
    scope = ' AND c.document_id IN (${List.filled(documentIds.length, '?').join(',')})';
    args.addAll(documentIds);
  }
  args.add(limit);
  return db.rawQuery('''
    SELECT c.id, c.id AS chunk_id, c.document_id, c.page_number,
           c.section, c.position, c.text AS full_text, substr(c.text, 1, 240) AS snip, 0.0 AS rank
    FROM chunks c JOIN documents d ON d.id = c.document_id
    WHERE d.status = 'ready' AND (${clauses.join(' OR ')})$scope
    ORDER BY c.document_id, c.position
    LIMIT ?
  ''', args);
}
