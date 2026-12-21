/// Physical copy availability state stored in `book_copies`.
enum CopyStatus {
  available('available', 'Available'),
  borrowed('borrowed', 'Borrowed'),
  damaged('damaged', 'Damaged'),
  lost('lost', 'Lost');

  const CopyStatus(this.value, this.label);

  final String value;
  final String label;

  static CopyStatus fromString(String? raw) {
    return CopyStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => CopyStatus.available,
    );
  }
}

/// Borrowing transaction lifecycle state stored in `borrowings`.
enum BorrowingStatus {
  active('active', 'Active'),
  returned('returned', 'Returned'),
  overdue('overdue', 'Overdue');

  const BorrowingStatus(this.value, this.label);

  final String value;
  final String label;

  static BorrowingStatus fromString(String? raw) {
    return BorrowingStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => BorrowingStatus.active,
    );
  }
}

/// Book catalog title stored in `books`.
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.isbn,
    required this.category,
    required this.callNumberPrefix,
    required this.totalCopies,
    required this.availableCopies,
    this.description = '',
  });

  final String id;
  final String title;
  final String author;
  final String isbn;
  final String category;
  final String callNumberPrefix;
  final int totalCopies;
  final int availableCopies;
  final String description;

  factory Book.fromMap(String id, Map<String, dynamic> data) {
    return Book(
      id: id,
      title: (data['title'] as String?) ?? '',
      author: (data['author'] as String?) ?? '',
      isbn: (data['isbn'] as String?) ?? '',
      category: (data['category'] as String?) ?? 'General',
      callNumberPrefix: (data['callNumberPrefix'] as String?) ?? 'Z100',
      totalCopies: (data['totalCopies'] as num?)?.toInt() ?? 0,
      availableCopies: (data['availableCopies'] as num?)?.toInt() ?? 0,
      description: (data['description'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'author': author,
      'isbn': isbn,
      'category': category,
      'callNumberPrefix': callNumberPrefix,
      'totalCopies': totalCopies,
      'availableCopies': availableCopies,
      'description': description,
    };
  }

  Book copyWith({
    int? totalCopies,
    int? availableCopies,
    String? title,
    String? author,
    String? isbn,
    String? category,
    String? callNumberPrefix,
    String? description,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      isbn: isbn ?? this.isbn,
      category: category ?? this.category,
      callNumberPrefix: callNumberPrefix ?? this.callNumberPrefix,
      totalCopies: totalCopies ?? this.totalCopies,
      availableCopies: availableCopies ?? this.availableCopies,
      description: description ?? this.description,
    );
  }
}

/// Physical copy of a book with a unique call number in `book_copies`.
class BookCopy {
  const BookCopy({
    required this.id,
    required this.bookId,
    required this.callNumber,
    required this.copyNumber,
    required this.status,
    this.condition = 'Good',
  });

  final String id;
  final String bookId;
  final String callNumber;
  final int copyNumber;
  final CopyStatus status;
  final String condition;

  factory BookCopy.fromMap(String id, Map<String, dynamic> data) {
    return BookCopy(
      id: id,
      bookId: (data['bookId'] as String?) ?? '',
      callNumber: (data['callNumber'] as String?) ?? '',
      copyNumber: (data['copyNumber'] as num?)?.toInt() ?? 1,
      status: CopyStatus.fromString(data['status'] as String?),
      condition: (data['condition'] as String?) ?? 'Good',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bookId': bookId,
      'callNumber': callNumber,
      'copyNumber': copyNumber,
      'status': status.value,
      'condition': condition,
    };
  }

  BookCopy copyWith({CopyStatus? status, String? condition}) {
    return BookCopy(
      id: id,
      bookId: bookId,
      callNumber: callNumber,
      copyNumber: copyNumber,
      status: status ?? this.status,
      condition: condition ?? this.condition,
    );
  }
}

/// Borrowing transaction stored in `borrowings`.
class BorrowingRecord {
  const BorrowingRecord({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.copyId,
    required this.callNumber,
    required this.studentId,
    required this.studentName,
    required this.borrowedAt,
    required this.dueDate,
    this.returnedAt,
    required this.status,
  });

  final String id;
  final String bookId;
  final String bookTitle;
  final String copyId;
  final String callNumber;
  final String studentId;
  final String studentName;
  final DateTime borrowedAt;
  final DateTime dueDate;
  final DateTime? returnedAt;
  final BorrowingStatus status;

  /// Loan length in days (due date minus borrow date).
  int get loanDays => dueDate.difference(borrowedAt).inDays;

  bool get isOverdue =>
      status == BorrowingStatus.overdue ||
      (status == BorrowingStatus.active && DateTime.now().isAfter(dueDate));

  int get daysOverdue {
    if (!isOverdue) return 0;
    final ref = returnedAt ?? DateTime.now();
    return ref.difference(dueDate).inDays.clamp(1, 9999);
  }

  factory BorrowingRecord.fromMap(String id, Map<String, dynamic> data) {
    DateTime parseDate(dynamic value, DateTime fallback) {
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value) ?? fallback;
      // Support Firestore Timestamp via dynamic `.toDate()` without importing cloud_firestore here.
      try {
        final dynamic dt = value?.toDate();
        if (dt is DateTime) return dt;
      } catch (_) {}
      return fallback;
    }

    final now = DateTime.now();
    return BorrowingRecord(
      id: id,
      bookId: (data['bookId'] as String?) ?? '',
      bookTitle: (data['bookTitle'] as String?) ?? '',
      copyId: (data['copyId'] as String?) ?? '',
      callNumber: (data['callNumber'] as String?) ?? '',
      studentId: (data['studentId'] as String?) ?? '',
      studentName: (data['studentName'] as String?) ?? '',
      borrowedAt: parseDate(data['borrowedAt'], now),
      dueDate: parseDate(data['dueDate'], now.add(const Duration(days: 7))),
      returnedAt: data['returnedAt'] != null
          ? parseDate(data['returnedAt'], now)
          : null,
      status: BorrowingStatus.fromString(data['status'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bookId': bookId,
      'bookTitle': bookTitle,
      'copyId': copyId,
      'callNumber': callNumber,
      'studentId': studentId,
      'studentName': studentName,
      'borrowedAt': borrowedAt.toIso8601String(),
      'dueDate': dueDate.toIso8601String(),
      'returnedAt': returnedAt?.toIso8601String(),
      'status': status.value,
    };
  }
}

/// Audit trail entry stored in `activity_logs`.
class ActivityLog {
  const ActivityLog({
    required this.id,
    required this.actorId,
    required this.action,
    required this.details,
    required this.timestamp,
  });

  final String id;
  final String actorId;
  final String action;
  final String details;
  final DateTime timestamp;

  factory ActivityLog.fromMap(String id, Map<String, dynamic> data) {
    DateTime parseDate(dynamic value) {
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
      try {
        final dynamic dt = value?.toDate();
        if (dt is DateTime) return dt;
      } catch (_) {}
      return DateTime.now();
    }

    return ActivityLog(
      id: id,
      actorId: (data['actorId'] as String?) ?? '',
      action: (data['action'] as String?) ?? '',
      details: (data['details'] as String?) ?? '',
      timestamp: parseDate(data['timestamp']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'actorId': actorId,
      'action': action,
      'details': details,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}

/// Generates a standardized library call number for a physical copy.
/// Example: prefix `QA76.73 .D37`, copyNumber `2` -> `QA76.73 .D37 c.2`.
String buildCallNumber(String prefix, int copyNumber) {
  final clean = prefix.trim().toUpperCase();
  return '$clean c.$copyNumber';
}

/// Normalizes a call number for case- and whitespace-insensitive matching.
String normalizeCallNumber(String callNumber) => callNumber
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'\.\s+'), '.')
    .toUpperCase();

final _trailingCopyNumber = RegExp(r'(?:^|\s)C\s*[.,]?\s*[0-9IL|!]+$');

/// Whether a call number (or prefix) already ends with a `c.<n>` copy suffix.
bool endsWithCopyNumber(String value) =>
    _trailingCopyNumber.hasMatch(normalizeCallNumber(value));

/// Strips a trailing `c.<n>` copy suffix, if present.
String stripCopyNumber(String value) => normalizeCallNumber(value)
    .replaceFirst(_trailingCopyNumber, '')
    .trim();

const _ocrConfusables = {
  'O': '0',
  'I': '1',
  'L': '1',
  'S': '5',
  'B': '8',
  'Z': '2',
  'G': '6',
};

/// Comparison key that ignores spacing/punctuation and common OCR confusions.
String callNumberMatchKey(String callNumber) {
  final compact = normalizeCallNumber(
    callNumber,
  ).replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return compact.split('').map((c) => _ocrConfusables[c] ?? c).join();
}

final _copySuffix = RegExp(r'^C\s*[.,]?\s*([0-9IL|!]+)$');
final _inlineCallNumber = RegExp(r'^(.+?)\s+C\s*[.,]?\s*([0-9IL|!]+)$');
final _callNumberPart = RegExp(r'^[A-Z0-9.][A-Z0-9.,\-/ ]{0,15}$');

String _normalizeOcrLine(String line) => normalizeCallNumber(
  line,
).replaceAll(RegExp(r'[.,;:]+$'), '').trim();

bool _isCallNumberPart(String line) {
  if (!_callNumberPart.hasMatch(line)) return false;
  final tokens = line.split(' ').where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty || tokens.length > 3) return false;
  return tokens.every((token) {
    final letters = token.replaceAll(RegExp(r'[^A-Z]'), '');
    return RegExp(r'[0-9.]').hasMatch(token) || letters.length <= 3;
  });
}

/// Extracts a call number (ending in `c.<n>`) from OCR label text.
String? extractCallNumber(String text) {
  final lines = text
      .split('\n')
      .map(_normalizeOcrLine)
      .where((line) => line.isNotEmpty)
      .toList();
  for (var i = lines.length - 1; i >= 0; i--) {
    final line = lines[i];
    String? body;
    String? copyRaw;
    final inlineMatch = _inlineCallNumber.firstMatch(line);
    if (inlineMatch != null) {
      body = inlineMatch.group(1);
      copyRaw = inlineMatch.group(2);
    } else {
      final suffixMatch = _copySuffix.firstMatch(line);
      if (suffixMatch == null) continue;
      copyRaw = suffixMatch.group(1);
      final parts = <String>[];
      for (var j = i - 1; j >= 0 && parts.length < 6; j--) {
        if (!_isCallNumberPart(lines[j])) break;
        parts.add(lines[j]);
      }
      if (parts.isEmpty) continue;
      body = parts.reversed.join(' ');
    }
    final normalizedBody = normalizeCallNumber(body!);
    if (!RegExp(r'[0-9]').hasMatch(normalizedBody)) continue;
    if (!RegExp(r'[A-Z.]').hasMatch(normalizedBody)) continue;
    final copyNumber = copyRaw!.replaceAll(RegExp(r'[IL|!]'), '1');
    return '$normalizedBody c.$copyNumber';
  }
  return null;
}
