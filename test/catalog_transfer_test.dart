import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/catalog_transfer.dart';

Book _book({
  String id = 'b1',
  String title = 'Clean Code',
  String author = 'Robert C. Martin',
  String isbn = '9780132350884',
  String category = 'Computer Science',
  String prefix = 'QA76.76 .M37',
  int total = 2,
  int available = 1,
  String description = 'A handbook.',
}) {
  return Book(
    id: id,
    title: title,
    author: author,
    isbn: isbn,
    category: category,
    callNumberPrefix: prefix,
    totalCopies: total,
    availableCopies: available,
    description: description,
  );
}

void main() {
  group('CSV catalog transfer', () {
    test('round-trips tricky values through export and import', () {
      final books = [
        _book(
          title: 'Dart, "In Action"',
          description: 'Line one\nLine two',
          total: 3,
          available: 2,
        ),
        _book(
          id: 'b2',
          title: '=SUM(A1:A2)',
          isbn: '0-13-235088-2',
          description: '',
        ),
      ];

      final csv = encodeCatalogCsv(books);
      final rows = decodeCatalogCsv(csv);

      expect(rows, hasLength(2));
      expect(rows[0].title, 'Dart, "In Action"');
      expect(rows[0].description, 'Line one\nLine two');
      expect(rows[0].copies, 3);
      expect(rows[1].title, '=SUM(A1:A2)');
      expect(rows[1].isbn, '0-13-235088-2');
      expect(rows.every((r) => r.error == null), isTrue);
    });

    test('accepts alias headers, defaults blank copies to 1', () {
      const csv = '\uFEFFTitle,Author,ISBN,Category,Call Number,Total Copies\n'
          'Book A,Author A,111,Cat,QA1,4\n'
          'Book B,Author B,222,Cat,QA2,\n';
      final rows = decodeCatalogCsv(csv);

      expect(rows[0].copies, 4);
      expect(rows[1].copies, 1);
      expect(rows[1].callNumberPrefix, 'QA2');
    });

    test('throws when a required column is missing', () {
      expect(
        () => decodeCatalogCsv('Title,Author\nA,B\n'),
        throwsA(isA<FormatException>()),
      );
    });

    test('skips duplicate ISBNs and flags invalid rows', () {
      const csv = 'Title,Author,ISBN,Category,Call Number Prefix,Copies\n'
          'Existing,Author,978-0-13-235088-4,Cat,QA1,1\n'
          'New Book,Author,999,Cat,QA2,2\n'
          'Same As New,Author,999,Cat,QA3,1\n'
          'No Category,,333,,QA4,1\n'
          ',Author,444,Cat,QA5,1\n'
          'Bad Copies,Author,555,Cat,QA6,99\n'
          'Copy Suffix,Author,666,Cat,QA7 c.1,1\n';

      final plan = planCatalogImport(
        decodeCatalogCsv(csv),
        ['9780132350884'],
      );

      expect(plan.rows.map((r) => r.isbn), ['999']);
      expect(plan.skippedDuplicates, 2);
      expect(plan.errors, hasLength(4));
      expect(plan.errors[0], contains('Row 5'));
      expect(plan.errors[3], contains('Call Number Prefix'));
    });
  });

  group('XLSX catalog transfer', () {
    test('round-trips through encodeCatalogXlsx and decodeCatalogFile', () {
      final books = [
        _book(title: 'Title, with comma', total: 4, available: 3),
        _book(id: 'b2', title: 'Other', isbn: '123', total: 1, available: 1),
      ];

      final bytes = encodeCatalogXlsx(books);
      final rows = decodeCatalogFile('catalog.XLSX', bytes);

      expect(rows, hasLength(2));
      expect(rows[0].title, 'Title, with comma');
      expect(rows[0].copies, 4);
      expect(rows[1].isbn, '123');
      expect(rows.every((r) => r.error == null), isTrue);
    });

    test('rejects unsupported extension and corrupt bytes', () {
      expect(
        () => decodeCatalogFile('catalog.xls', const []),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => decodeCatalogFile('catalog.xlsx', utf8.encode('not a zip')),
        throwsA(isA<FormatException>()),
      );
    });
  });

  test('export filename uses current date', () {
    expect(
      catalogExportFileName('csv', now: DateTime(2026, 3, 7)),
      'book_catalog_20260307.csv',
    );
  });
}
