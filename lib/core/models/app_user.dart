/// Supported system roles in LibraryTrack.
enum UserRole {
  student('student', 'Student'),
  librarian('librarian', 'Librarian'),
  libraryManager('library_manager', 'Library Manager');

  const UserRole(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static UserRole fromString(String? value) {
    return UserRole.values.firstWhere(
      (role) => role.firestoreValue == value,
      orElse: () => UserRole.student,
    );
  }
}

/// Authenticated LibraryTrack user backed by Firebase Auth and Firestore `users`.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.isActive = true,
  });

  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final bool isActive;

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      email: (data['email'] as String?) ?? '',
      displayName: (data['displayName'] as String?) ?? 'Library User',
      role: UserRole.fromString(data['role'] as String?),
      isActive: (data['isActive'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'role': role.firestoreValue,
      'isActive': isActive,
    };
  }
}
