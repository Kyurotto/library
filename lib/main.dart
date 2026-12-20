import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/services/auth_service.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';
import 'package:library_app/features/auth/auth_screen.dart';
import 'package:library_app/features/navigation/role_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await _initializeServices();
  runApp(
    LibraryTrackApp(
      authService: services.authService,
      libraryService: services.libraryService,
    ),
  );
}

Future<({AuthService authService, LibraryService libraryService})>
    _initializeServices() async {
  try {
    await Firebase.initializeApp();
    return (
      authService: FirebaseAuthService(),
      libraryService: FirestoreLibraryService(),
    );
  } catch (_) {
    // Firebase configuration files (firebase_options.dart / google-services.json)
    // are not yet present in this workspace; fall back to local preview services.
    return (
      authService: LocalPreviewAuthService(),
      libraryService: LocalPreviewLibraryService(),
    );
  }
}

/// Root widget for LibraryTrack.
class LibraryTrackApp extends StatelessWidget {
  const LibraryTrackApp({
    super.key,
    required this.authService,
    required this.libraryService,
  });

  final AuthService authService;
  final LibraryService libraryService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LibraryTrack',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: StreamBuilder<AppUser?>(
        stream: authService.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          final user = snapshot.data;
          if (user == null) {
            return AuthScreen(authService: authService);
          }

          return RoleShell(
            user: user,
            authService: authService,
            libraryService: libraryService,
          );
        },
      ),
    );
  }
}
