import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/core/services/auth_service.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/main.dart';

void main() {
  testWidgets('Login screen toggles to registration and signs into role shell',
      (WidgetTester tester) async {
    final authService = LocalPreviewAuthService();
    final libraryService = LocalPreviewLibraryService();

    await tester.pumpWidget(
      LibraryTrackApp(
        authService: authService,
        libraryService: libraryService,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to LibraryTrack'), findsOneWidget);

    // Toggle to registration mode and verify role selector appears.
    await tester.tap(find.text('Need an account? Register'));
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsWidgets);
    expect(find.text('Account role'), findsOneWidget);

    // Toggle back to sign-in mode and sign in as a librarian.
    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email address'),
      'librarian@ntc.edu.ph',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    // Librarian destinations and Dashboard KPIs should be visible.
    expect(find.text('Librarian'), findsOneWidget);
    expect(find.text('Circulation'), findsOneWidget);
    expect(find.text('Catalog'), findsOneWidget);
    expect(find.text('Library Overview'), findsOneWidget);
    expect(find.text('Registered Titles'), findsOneWidget);

    // Navigate to Catalog via rail icon and verify seeded books + Call Number Generator.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Book Catalog'), findsOneWidget);
    expect(find.text('Add Book'), findsOneWidget);

    await tester.tap(
      find.text('Clean Code: A Handbook of Agile Software Craftsmanship'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Physical Copies & Call Numbers'), findsOneWidget);
    expect(find.text('Generate Copy'), findsOneWidget);
  });

  testWidgets('Role shell switches between NavigationBar and NavigationRail',
      (WidgetTester tester) async {
    final authService = LocalPreviewAuthService();
    final libraryService = LocalPreviewLibraryService();

    // Mobile width (< 600px) -> NavigationBar
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await authService.signIn(
      email: 'student@ntc.edu.ph',
      password: 'password123',
    );

    await tester.pumpWidget(
      LibraryTrackApp(
        authService: authService,
        libraryService: libraryService,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    // Tablet/Desktop width (>= 600px) -> NavigationRail
    tester.view.physicalSize = const Size(1100, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('Circulation borrow/return and Manager reports work end-to-end',
      (WidgetTester tester) async {
    final authService = LocalPreviewAuthService();
    final libraryService = LocalPreviewLibraryService();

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

    // Navigate to Circulation tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.swap_horiz_outlined),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Circulation Desk'), findsOneWidget);

    // Borrow available copy QA76.76 .M37 C.2.
    await tester.enterText(
      find.widgetWithText(TextField, 'Copy Call Number'),
      'QA76.76 .M37 C.2',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Student ID'),
      '2024-00999',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Student Full Name'),
      'Ana Reyes',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm Borrow'));
    await tester.pumpAndSettle();

    expect(find.text('Borrowed QA76.76 .M37 C.2 successfully.'), findsOneWidget);

    // Check Overdue tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.schedule_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Overdue Books'), findsOneWidget);
    expect(find.text('Mark Returned'), findsOneWidget);

    // Switch to Library Manager and check Reports tab.
    await authService.signOut();
    await authService.signIn(
      email: 'manager@ntc.edu.ph',
      password: 'password123',
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.assessment_outlined),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Circulation Reports'), findsOneWidget);
    expect(find.text('Inventory by Category'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Most Borrowed Books'), 200);
    expect(find.text('Most Borrowed Books'), findsOneWidget);

    // Check Manager Logs tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.byIcon(Icons.receipt_long_outlined),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Activity Logs'), findsOneWidget);
    expect(find.textContaining('Borrowed Copy:'), findsWidgets);
  });
}
