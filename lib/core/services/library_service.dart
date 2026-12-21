import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:library_app/core/models/library_models.dart';

/// Abstraction for library inventory, copy generation, and circulation transactions.
abstract class LibraryService {
  Stream<List<Book>> watchBooks();
  Stream<List<BookCopy>> watchCopiesForBook(String bookId);
  Stream<List<BorrowingRecord>> watchBorrowings({String? studentId});
  Stream<List<ActivityLog>> watchActivityLogs();

  Future<void> seedSampleData({required String actorId});

  Future<Book> addBook({
    required String title,
    required String author,
    required String isbn,
    required String category,
    required String callNumberPrefix,
    required int initialCopies,
    String description = '',
  });

  Future<BookCopy> generateCopy({
    required String bookId,
    required String callNumberPrefix,
  });

  Future<BookCopy?> findCopyByCallNumber(String callNumber);

  /// Finds a catalog title whose prefix matches [callNumber] (copy suffix ignored).
  Future<Book?> findBookForCallNumber(String callNumber);

  Future<void> borrowCopy({
    required String callNumber,
    required String studentId,
    required String studentName,
    required String librarianId,
    int loanDays = 7,
  });

  Future<void> returnCopy({
    required String callNumber,
    required String librarianId,
    String conditionOnReturn = 'Good',
  });
}

/// Production implementation backed by Cloud Firestore with atomic transactions.
class FirestoreLibraryService implements LibraryService {
  FirestoreLibraryService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _books =>
      _db.collection('books');
  CollectionReference<Map<String, dynamic>> get _copies =>
      _db.collection('book_copies');
  CollectionReference<Map<String, dynamic>> get _borrowings =>
      _db.collection('borrowings');
  CollectionReference<Map<String, dynamic>> get _returns =>
      _db.collection('returns');
  CollectionReference<Map<String, dynamic>> get _logs =>
      _db.collection('activity_logs');

  @override
  Stream<List<Book>> watchBooks() {
    return _books.orderBy('title').snapshots().map(
          (snap) =>
              snap.docs.map((doc) => Book.fromMap(doc.id, doc.data())).toList(),
        );
  }

  @override
  Stream<List<BookCopy>> watchCopiesForBook(String bookId) {
    return _copies
        .where('bookId', isEqualTo: bookId)
        .orderBy('copyNumber')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => BookCopy.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<List<BorrowingRecord>> watchBorrowings({String? studentId}) {
    Query<Map<String, dynamic>> query = _borrowings;
    if (studentId != null && studentId.isNotEmpty) {
      query = query.where('studentId', isEqualTo: studentId);
    }
    return query.orderBy('borrowedAt', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((doc) => BorrowingRecord.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<List<ActivityLog>> watchActivityLogs() {
    return _logs.orderBy('timestamp', descending: true).limit(100).snapshots().map(
          (snap) => snap.docs
              .map((doc) => ActivityLog.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> seedSampleData({required String actorId}) async {
    final existing = await _books.limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final batch = _db.batch();
    final now = DateTime.now();

    final book1 = _books.doc();
    final book2 = _books.doc();
    batch.set(book1, const Book(
      id: '',
      title: 'Clean Code: A Handbook of Agile Software Craftsmanship',
      author: 'Robert C. Martin',
      isbn: '978-0132350884',
      category: 'Computer Science',
      callNumberPrefix: 'QA76.76 .M37',
      totalCopies: 2,
      availableCopies: 1,
      description: 'Best practices for writing readable, maintainable code.',
    ).toMap());
    batch.set(book2, const Book(
      id: '',
      title: 'Management Information Systems',
      author: 'Kenneth C. Laudon & Jane P. Laudon',
      isbn: '978-0136971276',
      category: 'Information Systems',
      callNumberPrefix: 'T58.6 .L38',
      totalCopies: 2,
      availableCopies: 1,
      description: 'Managing the digital firm and enterprise systems.',
    ).toMap());

    final copy1 = _copies.doc();
    final copy2 = _copies.doc();
    final copy3 = _copies.doc();
    final copy4 = _copies.doc();
    batch.set(copy1, BookCopy(
      id: '',
      bookId: book1.id,
      callNumber: 'QA76.76 .M37 C.1',
      copyNumber: 1,
      status: CopyStatus.borrowed,
    ).toMap());
    batch.set(copy2, BookCopy(
      id: '',
      bookId: book1.id,
      callNumber: 'QA76.76 .M37 C.2',
      copyNumber: 2,
      status: CopyStatus.available,
    ).toMap());
    batch.set(copy3, BookCopy(
      id: '',
      bookId: book2.id,
      callNumber: 'T58.6 .L38 C.1',
      copyNumber: 1,
      status: CopyStatus.borrowed,
    ).toMap());
    batch.set(copy4, BookCopy(
      id: '',
      bookId: book2.id,
      callNumber: 'T58.6 .L38 C.2',
      copyNumber: 2,
      status: CopyStatus.available,
    ).toMap());

    batch.set(_borrowings.doc(), BorrowingRecord(
      id: '',
      bookId: book1.id,
      bookTitle: 'Clean Code: A Handbook of Agile Software Craftsmanship',
      copyId: copy1.id,
      callNumber: 'QA76.76 .M37 C.1',
      studentId: '2024-00123',
      studentName: 'Maria Santos',
      borrowedAt: now.subtract(const Duration(days: 3)),
      dueDate: now.add(const Duration(days: 4)),
      status: BorrowingStatus.active,
    ).toMap());

    batch.set(_borrowings.doc(), BorrowingRecord(
      id: '',
      bookId: book2.id,
      bookTitle: 'Management Information Systems',
      copyId: copy3.id,
      callNumber: 'T58.6 .L38 C.1',
      studentId: '2024-00456',
      studentName: 'Juan Dela Cruz',
      borrowedAt: now.subtract(const Duration(days: 10)),
      dueDate: now.subtract(const Duration(days: 3)),
      status: BorrowingStatus.overdue,
    ).toMap());

    batch.set(_logs.doc(), ActivityLog(
      id: '',
      actorId: actorId,
      action: 'Seeded Library Data',
      details: 'Initialized sample books, physical copies, and borrowing records.',
      timestamp: now,
    ).toMap());

    await batch.commit();
  }

  @override
  Future<Book> addBook({
    required String title,
    required String author,
    required String isbn,
    required String category,
    required String callNumberPrefix,
    required int initialCopies,
    String description = '',
  }) async {
    final doc = _books.doc();
    final book = Book(
      id: doc.id,
      title: title.trim(),
      author: author.trim(),
      isbn: isbn.trim(),
      category: category.trim(),
      callNumberPrefix: callNumberPrefix.trim().toUpperCase(),
      totalCopies: initialCopies,
      availableCopies: initialCopies,
      description: description.trim(),
    );

    final batch = _db.batch();
    batch.set(doc, book.toMap());

    for (var i = 1; i <= initialCopies; i++) {
      final copyDoc = _copies.doc();
      final copy = BookCopy(
        id: copyDoc.id,
        bookId: doc.id,
        callNumber: buildCallNumber(book.callNumberPrefix, i),
        copyNumber: i,
        status: CopyStatus.available,
      );
      batch.set(copyDoc, copy.toMap());
    }

    batch.set(_logs.doc(), ActivityLog(
      id: '',
      actorId: 'system',
      action: 'Added Book',
      details: '${book.title} (${book.callNumberPrefix}, $initialCopies copies)',
      timestamp: DateTime.now(),
    ).toMap());

    await batch.commit();
    return book;
  }

  @override
  Future<BookCopy> generateCopy({
    required String bookId,
    required String callNumberPrefix,
  }) async {
    return _db.runTransaction((tx) async {
      final bookRef = _books.doc(bookId);
      final bookSnap = await tx.get(bookRef);
      if (!bookSnap.exists) {
        throw StateError('Book not found.');
      }

      final data = bookSnap.data()!;
      final nextCopyNum = ((data['totalCopies'] as num?)?.toInt() ?? 0) + 1;
      final available = ((data['availableCopies'] as num?)?.toInt() ?? 0) + 1;

      final copyRef = _copies.doc();
      final copy = BookCopy(
        id: copyRef.id,
        bookId: bookId,
        callNumber: buildCallNumber(callNumberPrefix, nextCopyNum),
        copyNumber: nextCopyNum,
        status: CopyStatus.available,
      );

      tx.set(copyRef, copy.toMap());
      tx.update(bookRef, {
        'totalCopies': nextCopyNum,
        'availableCopies': available,
      });
      tx.set(_logs.doc(), ActivityLog(
        id: '',
        actorId: 'system',
        action: 'Generated Copy',
        details: '${copy.callNumber} (Copy #$nextCopyNum)',
        timestamp: DateTime.now(),
      ).toMap());
      return copy;
    });
  }

  @override
  Future<BookCopy?> findCopyByCallNumber(String callNumber) async {
    final normalized = normalizeCallNumber(callNumber);
    if (normalized.isEmpty) return null;
    // shortcut: scans book_copies for normalized matching; add a normalized
    // field + equality query if the collection grows large.
    final snap = await _copies.get();
    final copies = [
      for (final doc in snap.docs) BookCopy.fromMap(doc.id, doc.data()),
    ];
    for (final copy in copies) {
      if (normalizeCallNumber(copy.callNumber) == normalized) return copy;
    }
    final matchKey = callNumberMatchKey(callNumber);
    for (final copy in copies) {
      if (callNumberMatchKey(copy.callNumber) == matchKey) return copy;
    }
    return null;
  }

  @override
  Future<Book?> findBookForCallNumber(String callNumber) async {
    final prefixKey = callNumberMatchKey(stripCopyNumber(callNumber));
    if (prefixKey.isEmpty) return null;
    final snap = await _books.get();
    for (final doc in snap.docs) {
      final book = Book.fromMap(doc.id, doc.data());
      if (callNumberMatchKey(book.callNumberPrefix) == prefixKey) return book;
    }
    return null;
  }

  @override
  Future<void> borrowCopy({
    required String callNumber,
    required String studentId,
    required String studentName,
    required String librarianId,
    int loanDays = 7,
  }) async {
    final copy = await findCopyByCallNumber(callNumber);
    if (copy == null) {
      throw StateError('No physical copy found for call number "$callNumber".');
    }

    await _db.runTransaction((tx) async {
      final copyRef = _copies.doc(copy.id);
      final bookRef = _books.doc(copy.bookId);

      final copySnap = await tx.get(copyRef);
      final bookSnap = await tx.get(bookRef);

      if (!copySnap.exists || !bookSnap.exists) {
        throw StateError('Book or copy record no longer exists.');
      }

      final currentStatus =
          CopyStatus.fromString(copySnap.data()!['status'] as String?);
      if (currentStatus != CopyStatus.available) {
        throw StateError('Copy ${copy.callNumber} is currently ${currentStatus.label}.');
      }

      final bookData = bookSnap.data()!;
      final available = (bookData['availableCopies'] as num?)?.toInt() ?? 0;
      final now = DateTime.now();
      final due = now.add(Duration(days: loanDays));

      final borrowingRef = _borrowings.doc();
      final record = BorrowingRecord(
        id: borrowingRef.id,
        bookId: copy.bookId,
        bookTitle: (bookData['title'] as String?) ?? '',
        copyId: copy.id,
        callNumber: copy.callNumber,
        studentId: studentId.trim(),
        studentName: studentName.trim(),
        borrowedAt: now,
        dueDate: due,
        status: BorrowingStatus.active,
      );

      tx.update(copyRef, {'status': CopyStatus.borrowed.value});
      tx.update(bookRef, {'availableCopies': (available - 1).clamp(0, 9999)});
      tx.set(borrowingRef, {
        ...record.toMap(),
        'librarianId': librarianId,
      });
      tx.set(_logs.doc(), ActivityLog(
        id: '',
        actorId: librarianId,
        action: 'Borrowed Copy',
        details: '${copy.callNumber} → $studentName ($studentId)',
        timestamp: now,
      ).toMap());
    });
  }

  @override
  Future<void> returnCopy({
    required String callNumber,
    required String librarianId,
    String conditionOnReturn = 'Good',
  }) async {
    final copy = await findCopyByCallNumber(callNumber);
    if (copy == null) {
      throw StateError('No physical copy found for call number "$callNumber".');
    }

    final activeBorrowSnap = await _borrowings
        .where('copyId', isEqualTo: copy.id)
        .where('status', whereIn: [
          BorrowingStatus.active.value,
          BorrowingStatus.overdue.value,
        ])
        .limit(1)
        .get();

    if (activeBorrowSnap.docs.isEmpty) {
      throw StateError('No active borrowing found for ${copy.callNumber}.');
    }

    final borrowDoc = activeBorrowSnap.docs.first;

    await _db.runTransaction((tx) async {
      final copyRef = _copies.doc(copy.id);
      final bookRef = _books.doc(copy.bookId);
      final bookSnap = await tx.get(bookRef);

      final now = DateTime.now();
      final borrowRecord =
          BorrowingRecord.fromMap(borrowDoc.id, borrowDoc.data());
      final daysOverdue = now.isAfter(borrowRecord.dueDate)
          ? now.difference(borrowRecord.dueDate).inDays.clamp(1, 9999)
          : 0;

      final isDamagedOrLost =
          conditionOnReturn == 'Damaged' || conditionOnReturn == 'Lost';
      final nextCopyStatus = conditionOnReturn == 'Lost'
          ? CopyStatus.lost
          : conditionOnReturn == 'Damaged'
              ? CopyStatus.damaged
              : CopyStatus.available;

      tx.update(copyRef, {
        'status': nextCopyStatus.value,
        'condition': conditionOnReturn,
      });

      if (!isDamagedOrLost && bookSnap.exists) {
        final available =
            (bookSnap.data()!['availableCopies'] as num?)?.toInt() ?? 0;
        tx.update(bookRef, {'availableCopies': available + 1});
      }

      tx.update(borrowDoc.reference, {
        'status': BorrowingStatus.returned.value,
        'returnedAt': now.toIso8601String(),
      });

      tx.set(_returns.doc(), {
        'borrowingId': borrowDoc.id,
        'copyId': copy.id,
        'returnedAt': now.toIso8601String(),
        'processedBy': librarianId,
        'daysOverdue': daysOverdue,
        'conditionOnReturn': conditionOnReturn,
      });
      tx.set(_logs.doc(), ActivityLog(
        id: '',
        actorId: librarianId,
        action: 'Returned Copy',
        details: '${copy.callNumber} ($conditionOnReturn)',
        timestamp: now,
      ).toMap());
    });
  }
}

/// In-memory preview implementation used when Firebase config files are not yet present.
class LocalPreviewLibraryService implements LibraryService {
  LocalPreviewLibraryService() {
    _seed();
  }

  final _booksController = StreamController<List<Book>>.broadcast();
  final _copiesController = StreamController<List<BookCopy>>.broadcast();
  final _borrowingsController =
      StreamController<List<BorrowingRecord>>.broadcast();
  final _logsController = StreamController<List<ActivityLog>>.broadcast();

  final List<Book> _books = [];
  final List<BookCopy> _copies = [];
  final List<BorrowingRecord> _borrowings = [];
  final List<ActivityLog> _logs = [];

  void _seed() {
    _books.addAll(const [
      Book(
        id: 'book-1',
        title: 'Clean Code: A Handbook of Agile Software Craftsmanship',
        author: 'Robert C. Martin',
        isbn: '978-0132350884',
        category: 'Computer Science',
        callNumberPrefix: 'QA76.76 .M37',
        totalCopies: 3,
        availableCopies: 2,
        description: 'Best practices for writing readable, maintainable code.',
      ),
      Book(
        id: 'book-2',
        title: 'Management Information Systems',
        author: 'Kenneth C. Laudon & Jane P. Laudon',
        isbn: '978-0136971276',
        category: 'Information Systems',
        callNumberPrefix: 'T58.6 .L38',
        totalCopies: 2,
        availableCopies: 1,
        description: 'Managing the digital firm and enterprise systems.',
      ),
      Book(
        id: 'book-3',
        title: 'Flutter Apprentice',
        author: 'Michael Katz & Kevin David Moore',
        isbn: '978-1950325771',
        category: 'Mobile Development',
        callNumberPrefix: 'QA76.73 .K38',
        totalCopies: 2,
        availableCopies: 2,
        description: 'Cross-platform mobile development with Flutter & Dart.',
      ),
    ]);

    _copies.addAll(const [
      BookCopy(
        id: 'copy-1',
        bookId: 'book-1',
        callNumber: 'QA76.76 .M37 C.1',
        copyNumber: 1,
        status: CopyStatus.borrowed,
      ),
      BookCopy(
        id: 'copy-2',
        bookId: 'book-1',
        callNumber: 'QA76.76 .M37 C.2',
        copyNumber: 2,
        status: CopyStatus.available,
      ),
      BookCopy(
        id: 'copy-3',
        bookId: 'book-1',
        callNumber: 'QA76.76 .M37 C.3',
        copyNumber: 3,
        status: CopyStatus.available,
      ),
      BookCopy(
        id: 'copy-4',
        bookId: 'book-2',
        callNumber: 'T58.6 .L38 C.1',
        copyNumber: 1,
        status: CopyStatus.borrowed,
      ),
      BookCopy(
        id: 'copy-5',
        bookId: 'book-2',
        callNumber: 'T58.6 .L38 C.2',
        copyNumber: 2,
        status: CopyStatus.available,
      ),
      BookCopy(
        id: 'copy-6',
        bookId: 'book-3',
        callNumber: 'QA76.73 .K38 C.1',
        copyNumber: 1,
        status: CopyStatus.available,
      ),
      BookCopy(
        id: 'copy-7',
        bookId: 'book-3',
        callNumber: 'QA76.73 .K38 C.2',
        copyNumber: 2,
        status: CopyStatus.available,
      ),
    ]);

    final now = DateTime.now();
    _borrowings.addAll([
      BorrowingRecord(
        id: 'borrow-1',
        bookId: 'book-1',
        bookTitle: 'Clean Code: A Handbook of Agile Software Craftsmanship',
        copyId: 'copy-1',
        callNumber: 'QA76.76 .M37 C.1',
        studentId: '2024-00123',
        studentName: 'Maria Santos',
        borrowedAt: now.subtract(const Duration(days: 3)),
        dueDate: now.add(const Duration(days: 4)),
        status: BorrowingStatus.active,
      ),
      BorrowingRecord(
        id: 'borrow-2',
        bookId: 'book-2',
        bookTitle: 'Management Information Systems',
        copyId: 'copy-4',
        callNumber: 'T58.6 .L38 C.1',
        studentId: '2024-00456',
        studentName: 'Juan Dela Cruz',
        borrowedAt: now.subtract(const Duration(days: 10)),
        dueDate: now.subtract(const Duration(days: 3)),
        status: BorrowingStatus.overdue,
      ),
    ]);

    _logs.addAll([
      ActivityLog(
        id: 'log-1',
        actorId: 'librarian',
        action: 'Borrowed Copy',
        details: 'QA76.76 .M37 C.1 → Maria Santos (2024-00123)',
        timestamp: now.subtract(const Duration(days: 3)),
      ),
      ActivityLog(
        id: 'log-2',
        actorId: 'librarian',
        action: 'Borrowed Copy',
        details: 'T58.6 .L38 C.1 → Juan Dela Cruz (2024-00456)',
        timestamp: now.subtract(const Duration(days: 10)),
      ),
    ]);
  }

  void _emitAll() {
    _booksController.add(List.unmodifiable(_books));
    _copiesController.add(List.unmodifiable(_copies));
    _borrowingsController.add(List.unmodifiable(_borrowings));
    _logsController.add(List.unmodifiable(_logs));
  }

  @override
  Stream<List<Book>> watchBooks() async* {
    yield List.unmodifiable(_books);
    yield* _booksController.stream;
  }

  @override
  Stream<List<BookCopy>> watchCopiesForBook(String bookId) async* {
    yield _copies.where((c) => c.bookId == bookId).toList();
    yield* _copiesController.stream.map(
      (all) => all.where((c) => c.bookId == bookId).toList(),
    );
  }

  @override
  Stream<List<BorrowingRecord>> watchBorrowings({String? studentId}) async* {
    List<BorrowingRecord> filter(List<BorrowingRecord> list) {
      if (studentId == null || studentId.isEmpty) return list;
      return list.where((b) => b.studentId == studentId).toList();
    }

    yield filter(List.unmodifiable(_borrowings));
    yield* _borrowingsController.stream.map(filter);
  }

  @override
  Stream<List<ActivityLog>> watchActivityLogs() async* {
    yield List.unmodifiable(_logs);
    yield* _logsController.stream;
  }

  @override
  Future<void> seedSampleData({required String actorId}) async {
    if (_books.isNotEmpty) return;
    _seed();
    _emitAll();
  }

  @override
  Future<Book> addBook({
    required String title,
    required String author,
    required String isbn,
    required String category,
    required String callNumberPrefix,
    required int initialCopies,
    String description = '',
  }) async {
    final id = 'book-${_books.length + 1}';
    final prefix = callNumberPrefix.trim().toUpperCase();
    final book = Book(
      id: id,
      title: title.trim(),
      author: author.trim(),
      isbn: isbn.trim(),
      category: category.trim(),
      callNumberPrefix: prefix,
      totalCopies: initialCopies,
      availableCopies: initialCopies,
      description: description.trim(),
    );
    _books.add(book);

    for (var i = 1; i <= initialCopies; i++) {
      _copies.add(
        BookCopy(
          id: 'copy-${_copies.length + 1}',
          bookId: id,
          callNumber: buildCallNumber(prefix, i),
          copyNumber: i,
          status: CopyStatus.available,
        ),
      );
    }

    _logs.insert(
      0,
      ActivityLog(
        id: 'log-${_logs.length + 1}',
        actorId: 'system',
        action: 'Added Book',
        details: '${book.title} (${book.callNumberPrefix}, $initialCopies copies)',
        timestamp: DateTime.now(),
      ),
    );
    _emitAll();
    return book;
  }

  @override
  Future<BookCopy> generateCopy({
    required String bookId,
    required String callNumberPrefix,
  }) async {
    final bookIndex = _books.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) throw StateError('Book not found.');

    final book = _books[bookIndex];
    final nextNum = book.totalCopies + 1;
    final copy = BookCopy(
      id: 'copy-${_copies.length + 1}',
      bookId: bookId,
      callNumber: buildCallNumber(callNumberPrefix, nextNum),
      copyNumber: nextNum,
      status: CopyStatus.available,
    );

    _copies.add(copy);
    _books[bookIndex] = book.copyWith(
      totalCopies: nextNum,
      availableCopies: book.availableCopies + 1,
    );
    _logs.insert(
      0,
      ActivityLog(
        id: 'log-${_logs.length + 1}',
        actorId: 'system',
        action: 'Generated Copy',
        details: '${copy.callNumber} (Copy #$nextNum)',
        timestamp: DateTime.now(),
      ),
    );
    _emitAll();
    return copy;
  }

  int _findCopyIndex(String callNumber) {
    final normalized = normalizeCallNumber(callNumber);
    if (normalized.isEmpty) return -1;
    final exact = _copies.indexWhere(
      (c) => normalizeCallNumber(c.callNumber) == normalized,
    );
    if (exact != -1) return exact;
    final matchKey = callNumberMatchKey(callNumber);
    return _copies.indexWhere((c) => callNumberMatchKey(c.callNumber) == matchKey);
  }

  @override
  Future<BookCopy?> findCopyByCallNumber(String callNumber) async {
    final index = _findCopyIndex(callNumber);
    return index == -1 ? null : _copies[index];
  }

  @override
  Future<Book?> findBookForCallNumber(String callNumber) async {
    final prefixKey = callNumberMatchKey(stripCopyNumber(callNumber));
    if (prefixKey.isEmpty) return null;
    for (final book in _books) {
      if (callNumberMatchKey(book.callNumberPrefix) == prefixKey) return book;
    }
    return null;
  }

  @override
  Future<void> borrowCopy({
    required String callNumber,
    required String studentId,
    required String studentName,
    required String librarianId,
    int loanDays = 7,
  }) async {
    final copyIndex = _findCopyIndex(callNumber);
    if (copyIndex == -1) {
      throw StateError('No physical copy found for call number "$callNumber".');
    }

    final copy = _copies[copyIndex];
    if (copy.status != CopyStatus.available) {
      throw StateError('Copy ${copy.callNumber} is currently ${copy.status.label}.');
    }

    final bookIndex = _books.indexWhere((b) => b.id == copy.bookId);
    if (bookIndex == -1) throw StateError('Book record not found.');

    final book = _books[bookIndex];
    final now = DateTime.now();

    _copies[copyIndex] = copy.copyWith(status: CopyStatus.borrowed);
    _books[bookIndex] = book.copyWith(
      availableCopies: (book.availableCopies - 1).clamp(0, 9999),
    );
    _borrowings.insert(
      0,
      BorrowingRecord(
        id: 'borrow-${_borrowings.length + 1}',
        bookId: book.id,
        bookTitle: book.title,
        copyId: copy.id,
        callNumber: copy.callNumber,
        studentId: studentId.trim(),
        studentName: studentName.trim(),
        borrowedAt: now,
        dueDate: now.add(Duration(days: loanDays)),
        status: BorrowingStatus.active,
      ),
    );
    _logs.insert(
      0,
      ActivityLog(
        id: 'log-${_logs.length + 1}',
        actorId: librarianId,
        action: 'Borrowed Copy',
        details: '${copy.callNumber} → $studentName ($studentId)',
        timestamp: now,
      ),
    );

    _emitAll();
  }

  @override
  Future<void> returnCopy({
    required String callNumber,
    required String librarianId,
    String conditionOnReturn = 'Good',
  }) async {
    final copyIndex = _findCopyIndex(callNumber);
    if (copyIndex == -1) {
      throw StateError('No physical copy found for call number "$callNumber".');
    }

    final copy = _copies[copyIndex];
    final borrowIndex = _borrowings.indexWhere(
      (b) =>
          b.copyId == copy.id &&
          (b.status == BorrowingStatus.active ||
              b.status == BorrowingStatus.overdue),
    );
    if (borrowIndex == -1) {
      throw StateError('No active borrowing found for ${copy.callNumber}.');
    }

    final isDamagedOrLost =
        conditionOnReturn == 'Damaged' || conditionOnReturn == 'Lost';
    final nextStatus = conditionOnReturn == 'Lost'
        ? CopyStatus.lost
        : conditionOnReturn == 'Damaged'
            ? CopyStatus.damaged
            : CopyStatus.available;

    _copies[copyIndex] = copy.copyWith(
      status: nextStatus,
      condition: conditionOnReturn,
    );

    if (!isDamagedOrLost) {
      final bookIndex = _books.indexWhere((b) => b.id == copy.bookId);
      if (bookIndex != -1) {
        final book = _books[bookIndex];
        _books[bookIndex] =
            book.copyWith(availableCopies: book.availableCopies + 1);
      }
    }

    final existing = _borrowings[borrowIndex];
    _borrowings[borrowIndex] = BorrowingRecord(
      id: existing.id,
      bookId: existing.bookId,
      bookTitle: existing.bookTitle,
      copyId: existing.copyId,
      callNumber: existing.callNumber,
      studentId: existing.studentId,
      studentName: existing.studentName,
      borrowedAt: existing.borrowedAt,
      dueDate: existing.dueDate,
      returnedAt: DateTime.now(),
      status: BorrowingStatus.returned,
    );
    _logs.insert(
      0,
      ActivityLog(
        id: 'log-${_logs.length + 1}',
        actorId: librarianId,
        action: 'Returned Copy',
        details: '${copy.callNumber} ($conditionOnReturn)',
        timestamp: DateTime.now(),
      ),
    );

    _emitAll();
  }
}
