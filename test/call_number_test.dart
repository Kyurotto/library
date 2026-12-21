import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/core/models/library_models.dart';

void main() {
  test(
    'normalizeCallNumber matches buildCallNumber ignoring case and spacing',
    () {
      final built = buildCallNumber(' NB 623 .C3 S45 1968 ', 1);
      expect(built, 'NB 623 .C3 S45 1968 c.1');
      expect(
        normalizeCallNumber('  nb 623 .c3   s45 1968 c.1 '),
        'NB 623 .C3 S45 1968 C.1',
      );
      expect(
        normalizeCallNumber(built),
        normalizeCallNumber('NB 623 .C3 S45 1968 C.1'),
      );
      expect(normalizeCallNumber(' \t '), '');
    },
  );

  test('extractCallNumber joins OCR lines into a call number', () {
    expect(
      extractCallNumber('NB\n623\n.C3\nS45\n1968\nc.1'),
      'NB 623 .C3 S45 1968 c.1',
    );
    expect(
      extractCallNumber('  nb 623 .c3 s45 1968 c. 1 '),
      'NB 623 .C3 S45 1968 c.1',
    );
    expect(
      extractCallNumber('NB\n623\n. C3\nS45\n1968\nc . l'),
      'NB 623 .C3 S45 1968 c.1',
    );
    expect(extractCallNumber('NB 623 .C3 S45 1968'), isNull);
  });

  test('extractCallNumber ignores surrounding text and validates body', () {
    expect(
      extractCallNumber('LIBRARY\nNB\n623\n.C3\nS45\n1968\nc.1\nAvailable'),
      'NB 623 .C3 S45 1968 c.1',
    );
    expect(extractCallNumber('Call number\nc.1'), isNull);
    expect(extractCallNumber('1968\nc.1'), isNull);
  });

  test('detects and strips trailing copy suffixes', () {
    expect(endsWithCopyNumber('NB 623 .C3 S45 1968 c.1'), isTrue);
    expect(endsWithCopyNumber('NB 623 .C3 S45 1968 C. l'), isTrue);
    expect(endsWithCopyNumber('NB 623 .C3 S45 1968'), isFalse);
    expect(stripCopyNumber('NB 623 .C3 545 l968 c.l'), 'NB 623 .C3 545 L968');
    expect(stripCopyNumber('NB 623 .C3 S45 1968 c.1'), 'NB 623 .C3 S45 1968');
    expect(stripCopyNumber('NB 623 .C3 S45 1968'), 'NB 623 .C3 S45 1968');
  });

  test('callNumberMatchKey tolerates OCR confusions but not copy number', () {
    expect(
      callNumberMatchKey('NB 623 .C3 545 1968 c.l'),
      callNumberMatchKey('NB 623 .C3 S45 1968 C.1'),
    );
    expect(
      callNumberMatchKey('NB 623 .C3 S45 1968 c.1'),
      isNot(callNumberMatchKey('NB 623 .C3 S45 1968 c.2')),
    );
  });
}
