import 'package:flutter_test/flutter_test.dart';
import 'package:documind/core/constants/doc_formats.dart';

void main() {
  test('detects supported extensions in real filenames', () {
    expect(DocFormat.fromExtension('Notes.pdf'), DocFormat.pdf);
    expect(DocFormat.fromExtension('report.final.DOCX'), DocFormat.docx);
    expect(DocFormat.fromExtension('বাংলা notes.txt'), DocFormat.txt);
    expect(DocFormat.fromExtension('README.md'), DocFormat.markdown);
    expect(DocFormat.fromExtension('.PDF'), DocFormat.pdf);
    expect(DocFormat.fromExtension('pdf'), DocFormat.pdf);
    expect(DocFormat.fromExtension('notes.pdf.exe'), DocFormat.unknown);
  });
}
