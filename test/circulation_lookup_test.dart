import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/core/services/auth_service.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/main.dart';

void main() {
  test('LocalPreview matches copies despite OCR character confusions', () async {
    final libraryService = LocalPreviewLibraryService();
    await libraryService.addBook(
      title: 'Cataloging Test',
      author: 'Test Author',
      isbn: '9780000000000',
      category: 'General',
      callNumberPrefix: 'NB 623 .C3 S45 1968',
      initialCopies: 1,
    );

    final copy = await libraryService.findCopyByCallNumber(
      'NB 623 .C3 545 l968 c.l',
    );
    expect(copy?.callNumber, 'NB 623 .C3 S45 1968 c.1');
    expect(
      await libraryService.findCopyByCallNumber('NB 623 .C3 S45 1968 c.2'),
      isNull,
    );

    await libraryService.borrowCopy(
      callNumber: 'NB 623 .C3 545 l968 c.l',
      studentId: '2024-00999',
      studentName: 'Ana Reyes',
      librarianId: 'librarian-1',
    );
    final afterBorrow = await libraryService.findCopyByCallNumber(
      'NB 623 .C3 S45 1968 c.1',
    );
    expect(afterBorrow?.status.label, 'Borrowed');
  });

  test('finds catalog book prefix when no copy matches scanned call number',
      () async {
    final libraryService = LocalPreviewLibraryService();
    await libraryService.addBook(
      title: 'Cataloging Test',
      author: 'Test Author',
      isbn: '9780000000000',
      category: 'General',
      callNumberPrefix: 'NB 623 .C3 S45 1968',
      initialCopies: 1,
    );

    final book =
        await libraryService.findBookForCallNumber('NB 623 .C3 545 l968 c.2');
    expect(book?.title, 'Cataloging Test');
    expect(
      await libraryService.findBookForCallNumber('QA 999 .X1 c.1'),
      isNull,
    );
  });

  testWidgets(
    'Circulation matches generated call numbers ignoring case and whitespace',
    (WidgetTester tester) async {
      final authService = LocalPreviewAuthService();
      final libraryService = LocalPreviewLibraryService();

      await libraryService.addBook(
        title: 'Cataloging Test',
        author: 'Test Author',
        isbn: '9780000000000',
        category: 'General',
        callNumberPrefix: 'NB 623 .C3 S45 1968',
        initialCopies: 1,
      );
      await authService.signIn(
        email: 'librarian@ntc.edu.ph',
        password: 'password123',
      );

      await tester.pumpWidget(
        LibraryTrackApp(
          authService: authService,
          libraryService: libraryService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.byIcon(Icons.swap_horiz_outlined),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Copy Call Number'),
        '  nb 623 .c3   s45 1968 c.1 ',
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Lookup'));
      await tester.pumpAndSettle();

      expect(
        find.text('NB 623 .C3 S45 1968 c.1 — Available (Good)'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Student ID'),
        '2024-00999',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Student Full Name'),
        'Ana Reyes',
      );
      final confirmBorrow =
          find.widgetWithText(FilledButton, 'Confirm Borrow');
      await tester.ensureVisible(confirmBorrow);
      await tester.pumpAndSettle();
      await tester.tap(confirmBorrow);
      await tester.pumpAndSettle();

      expect(
        find.text('NB 623 .C3 S45 1968 c.1 — Borrowed (Good)'),
        findsOneWidget,
      );
    },
  );
}
