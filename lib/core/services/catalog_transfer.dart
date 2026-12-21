import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:library_app/core/models/library_models.dart';

/// Spreadsheet columns shared by CSV and XLSX catalog export/import.
const catalogColumns = <String>[
  'Title',
  'Author',
  'ISBN',
  'Category',
  'Call Number Prefix',
  'Copies',
  'Available Copies',
  'Description',
];

const _columnAliases = <String, Set<String>>{
  'title': {'title'},
  'author': {'author'},
  'isbn': {'isbn'},
  'category': {'category'},
  'callNumberPrefix': {'callnumberprefix', 'callnumber', 'callprefix'},
  'copies': {'copies', 'totalcopies', 'initialcopies', 'quantity'},
  'description': {'description'},
};

const _requiredColumns = <String, String>{
  'title': 'Title',
  'author': 'Author',
  'isbn': 'ISBN',
  'category': 'Category',
  'callNumberPrefix': 'Call Number Prefix',
};

/// One parsed spreadsheet row, validated against the Add Book rules.
class CatalogImportRow {
  const CatalogImportRow({
    required this.rowNumber,
    required this.title,
    required this.author,
    required this.isbn,
    required this.category,
    required this.callNumberPrefix,
    required this.copies,
    required this.description,
    this.error,
  });

  final int rowNumber;
  final String title;
  final String author;
  final String isbn;
  final String category;
  final String callNumberPrefix;
  final int copies;
  final String description;
  final String? error;
}

/// Import rows split into importable, duplicate, and invalid buckets.
class CatalogImportPlan {
  const CatalogImportPlan({
    required this.rows,
    required this.skippedDuplicates,
    required this.errors,
  });

  final List<CatalogImportRow> rows;
  final int skippedDuplicates;
  final List<String> errors;
}

String catalogExportFileName(String extension, {DateTime? now}) {
  final d = now ?? DateTime.now();
  final stamp = '${d.year}'
      '${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';
  return 'book_catalog_$stamp.$extension';
}

String encodeCatalogCsv(List<Book> books) {
  final buffer = StringBuffer()
    ..writeln(catalogColumns.map(_csvField).join(','));
  for (final book in books) {
    buffer.writeln(_bookCells(book).map(_csvField).join(','));
  }
  return buffer.toString();
}

Uint8List encodeCatalogXlsx(List<Book> books) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.tables.keys.first;
  excel.rename(defaultSheet, 'Catalog');
  final sheet = excel['Catalog'];

  sheet.appendRow(
    catalogColumns.map<CellValue?>((h) => TextCellValue(h)).toList(),
  );
  for (final book in books) {
    final cells = _bookCells(book);
    sheet.appendRow([
      TextCellValue(cells[0]),
      TextCellValue(cells[1]),
      TextCellValue(cells[2]),
      TextCellValue(cells[3]),
      TextCellValue(cells[4]),
      IntCellValue(book.totalCopies),
      IntCellValue(book.availableCopies),
      TextCellValue(cells[7]),
    ]);
  }

  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('Failed to encode the .xlsx workbook.');
  }
  return Uint8List.fromList(bytes);
}

List<CatalogImportRow> decodeCatalogFile(String fileName, List<int> bytes) {
  final dot = fileName.lastIndexOf('.');
  final extension = dot == -1 ? '' : fileName.substring(dot + 1).toLowerCase();
  switch (extension) {
    case 'csv':
      return decodeCatalogCsv(_decodeCsvBytes(bytes));
    case 'xlsx':
      return decodeCatalogXlsx(bytes);
    default:
      throw FormatException(
        extension.isEmpty
            ? 'File has no extension. Use .csv or .xlsx.'
            : 'Unsupported file type ".$extension". Use .csv or .xlsx.',
      );
  }
}

List<CatalogImportRow> decodeCatalogCsv(String content) {
  final text = content.startsWith('\uFEFF') ? content.substring(1) : content;
  return _rowsFromTable(_parseCsv(text), unguardFormulas: true);
}

List<CatalogImportRow> decodeCatalogXlsx(List<int> bytes) {
  final Excel excel;
  try {
    excel = Excel.decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('Not a valid .xlsx file.');
  }
  if (excel.tables.isEmpty) {
    throw const FormatException('The workbook has no sheets.');
  }
  final sheet = excel.tables['Catalog'] ?? excel.tables.values.first;
  final table = sheet.rows
      .map((row) => row.map((cell) => cell?.value?.toString() ?? '').toList())
      .toList();
  return _rowsFromTable(table, unguardFormulas: false);
}

/// Drops invalid and duplicate-ISBN rows; duplicates are counted, not errors.
CatalogImportPlan planCatalogImport(
  List<CatalogImportRow> rows,
  Iterable<String> existingIsbns,
) {
  final seen = existingIsbns
      .map(_isbnKey)
      .where((k) => k.isNotEmpty)
      .toSet();
  final valid = <CatalogImportRow>[];
  final errors = <String>[];
  var skipped = 0;

  for (final row in rows) {
    if (row.error != null) {
      errors.add('Row ${row.rowNumber}: ${row.error}');
      continue;
    }
    if (!seen.add(_isbnKey(row.isbn))) {
      skipped++;
      continue;
    }
    valid.add(row);
  }

  return CatalogImportPlan(
    rows: valid,
    skippedDuplicates: skipped,
    errors: errors,
  );
}

List<String> _bookCells(Book book) => [
      book.title,
      book.author,
      book.isbn,
      book.category,
      book.callNumberPrefix,
      '${book.totalCopies}',
      '${book.availableCopies}',
      book.description,
    ];

String _csvField(String value) {
  // Block spreadsheet formula injection (e.g. a title starting with "=").
  var v = value;
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(v)) {
    v = "'$v";
  }
  if (v.contains(RegExp(r'[",\r\n]'))) {
    return '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

List<List<String>> _parseCsv(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < input.length; i++) {
    final c = input[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\r' || c == '\n') {
      if (c == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

List<CatalogImportRow> _rowsFromTable(
  List<List<String>> table, {
  required bool unguardFormulas,
}) {
  if (table.isEmpty) {
    throw const FormatException('The file is empty.');
  }

  final header = table.first.map(_normalizeHeader).toList();
  final index = <String, int>{};
  for (final entry in _columnAliases.entries) {
    final i = header.indexWhere(entry.value.contains);
    if (i != -1) index[entry.key] = i;
  }

  final missing = _requiredColumns.entries
      .where((e) => !index.containsKey(e.key))
      .map((e) => e.value)
      .toList();
  if (missing.isNotEmpty) {
    throw FormatException('Missing column(s): ${missing.join(', ')}.');
  }

  final rows = <CatalogImportRow>[];
  for (var r = 1; r < table.length; r++) {
    final cells = table[r];
    if (cells.every((c) => c.trim().isEmpty)) continue;

    String cell(String key) {
      final i = index[key];
      if (i == null || i >= cells.length) return '';
      var value = cells[i].trim();
      if (unguardFormulas &&
          value.length > 1 &&
          value.startsWith("'") &&
          RegExp(r'^[=+\-@\t\r]').hasMatch(value.substring(1))) {
        value = value.substring(1);
      }
      return value;
    }

    final title = cell('title');
    final author = cell('author');
    final isbn = cell('isbn');
    final category = cell('category');
    final prefix = cell('callNumberPrefix');
    final description = cell('description');

    final missingFields = <String>[
      if (title.isEmpty) 'Title',
      if (author.isEmpty) 'Author',
      if (isbn.isEmpty) 'ISBN',
      if (category.isEmpty) 'Category',
      if (prefix.isEmpty) 'Call Number Prefix',
    ];

    String? error;
    var copies = 1;
    if (missingFields.isNotEmpty) {
      error = 'missing ${missingFields.join(', ')}';
    } else if (endsWithCopyNumber(prefix)) {
      error = 'Call Number Prefix must not include "(c.1)"';
    } else {
      final rawCopies = cell('copies');
      if (rawCopies.isNotEmpty) {
        final parsed = int.tryParse(rawCopies);
        if (parsed == null || parsed < 1 || parsed > 50) {
          error = 'Copies must be a whole number from 1 to 50';
        } else {
          copies = parsed;
        }
      }
    }

    rows.add(
      CatalogImportRow(
        rowNumber: r + 1,
        title: title,
        author: author,
        isbn: isbn,
        category: category,
        callNumberPrefix: prefix,
        copies: copies,
        description: description,
        error: error,
      ),
    );
  }
  return rows;
}

String _normalizeHeader(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

String _isbnKey(String isbn) =>
    isbn.toLowerCase().replaceAll(RegExp(r'[^0-9x]'), '');

String _decodeCsvBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}
