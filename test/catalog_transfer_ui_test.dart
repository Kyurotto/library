import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/services/auth_service.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/main.dart';

void main() {
  testWidgets('Librarian and manager see catalog transfer menu; student does not',
      (WidgetTester tester) async {
    final authService = LocalPreviewAuthService();
    final libraryService = LocalPreviewLibraryService();

    await authService.signIn(
      email: 'librarian@ntc.edu.ph',
      password: 'password123',
    );
    await tester.pumpWidget(
      LibraryTrackApp(authService: authService, libraryService: libraryService),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Import / Export catalog'));
    await tester.pumpAndSettle();
    expect(find.text('Export CSV'), findsOneWidget);
    expect(find.text('Export Excel (.xlsx)'), findsOneWidget);
    expect(find.text('Import CSV / XLSX'), findsOneWidget);

    // Close menu, switch to manager, open Inventory (same catalog view).
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await authService.signOut();
    await authService.signIn(
      email: 'manager@ntc.edu.ph',
      password: 'password123',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.inventory_2_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Import / Export catalog'), findsOneWidget);

    // Student catalog has no transfer menu.
    await authService.signOut();
    await tester.pumpAndSettle();
    await authService.signIn(
      email: 'student@ntc.edu.ph',
      password: 'password123',
    );
    await tester.pumpAndSettle();
    expect(find.text('Book Catalog'), findsOneWidget);
    expect(find.byTooltip('Import / Export catalog'), findsNothing);
  });
}
