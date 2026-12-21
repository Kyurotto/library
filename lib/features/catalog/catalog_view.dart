import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/catalog_transfer.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';

/// Searchable book catalog with copy availability and Call Number Generator.
class CatalogView extends StatefulWidget {
  const CatalogView({
    super.key,
    required this.user,
    required this.libraryService,
  });

  final AppUser user;
  final LibraryService libraryService;

  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<CatalogView> {
  final _searchController = TextEditingController();
  String _query = '';
  String _selectedCategory = 'All';
  bool _transferring = false;

  bool get _canManageBooks =>
      widget.user.role == UserRole.librarian ||
      widget.user.role == UserRole.libraryManager;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: widget.libraryService.watchBooks(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allBooks = snapshot.data ?? const <Book>[];
        final categories = <String>{
          'All',
          ...allBooks.map((b) => b.category).where((c) => c.isNotEmpty),
        }.toList();

        final filtered = allBooks.where((book) {
          final matchesCategory = _selectedCategory == 'All' ||
              book.category == _selectedCategory;
          if (!matchesCategory) return false;
          if (_query.isEmpty) return true;
          final q = _query.toLowerCase();
          return book.title.toLowerCase().contains(q) ||
              book.author.toLowerCase().contains(q) ||
              book.isbn.toLowerCase().contains(q) ||
              book.callNumberPrefix.toLowerCase().contains(q);
        }).toList();

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                _CatalogHeader(
                  canManageBooks: _canManageBooks,
                  busy: _transferring,
                  onAddBook: () => _showAddBookDialog(context),
                  onExportCsv: () => _exportCatalog(allBooks, 'csv'),
                  onExportXlsx: () => _exportCatalog(allBooks, 'xlsx'),
                  onImport: () => _importCatalog(allBooks),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search by title, author, ISBN, or call number...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: categories.map((category) {
                      final selected = category == _selectedCategory;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(category),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedCategory = category),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),
                if (filtered.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          'No matching books found.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyLarge
                              ?.copyWith(color: AppTheme.textSecondary),
                        ),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final columns = width >= AppTheme.tabletMax
                          ? 3
                          : width >= AppTheme.mobileMax
                              ? 2
                              : 1;
                      const spacing = 16.0;
                      final cardWidth =
                          (width - spacing * (columns - 1)) / columns;

                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: filtered
                            .map(
                              (book) => SizedBox(
                                width: cardWidth,
                                child: _BookCard(
                                  book: book,
                                  onTap: () => _showBookDetails(context, book),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportCatalog(List<Book> books, String format) async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      final isCsv = format == 'csv';
      final bytes = isCsv
          ? Uint8List.fromList(utf8.encode(encodeCatalogCsv(books)))
          : encodeCatalogXlsx(books);
      final fileName = catalogExportFileName(format);
      final saved = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: isCsv
            ? 'text/csv'
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      if (saved != null) {
        _showSnack('Exported ${books.length} books to $fileName.');
      }
    } catch (e) {
      if (mounted) _showSnack('Export failed: $e');
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _importCatalog(List<Book> existingBooks) async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Import catalog (.csv or .xlsx)',
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx'],
      );
      if (file == null || !mounted) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      final parsed = decodeCatalogFile(file.name, bytes);
      final plan = planCatalogImport(
        parsed,
        existingBooks.map((b) => b.isbn),
      );

      var imported = 0;
      for (final row in plan.rows) {
        await widget.libraryService.addBook(
          title: row.title,
          author: row.author,
          isbn: row.isbn,
          category: row.category,
          callNumberPrefix: row.callNumberPrefix,
          initialCopies: row.copies,
          description: row.description,
        );
        imported++;
      }
      if (!mounted) return;

      final parts = <String>[
        'Imported $imported book${imported == 1 ? '' : 's'}',
        if (plan.skippedDuplicates > 0)
          'skipped ${plan.skippedDuplicates} duplicate(s)',
        if (plan.errors.isNotEmpty) '${plan.errors.length} invalid row(s)',
      ];
      _showSnack('${parts.join(', ')}.');
      if (plan.errors.isNotEmpty) {
        await _showImportErrors(plan.errors);
      }
    } on FormatException catch (e) {
      if (mounted) _showSnack('Import failed: ${e.message}');
    } catch (e) {
      if (mounted) _showSnack('Import failed: $e');
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _showImportErrors(List<String> errors) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${errors.length} row(s) not imported'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Text([
              ...errors.take(20),
              if (errors.length > 20) '...and ${errors.length - 20} more',
            ].join('\n')),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddBookDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final authorCtrl = TextEditingController();
    final isbnCtrl = TextEditingController();
    final categoryCtrl = TextEditingController(text: 'Computer Science');
    final prefixCtrl = TextEditingController();
    final copiesCtrl = TextEditingController(text: '1');
    final descCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add New Book & Generate Copies'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Title'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: authorCtrl,
                      decoration: const InputDecoration(labelText: 'Author'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: isbnCtrl,
                      decoration: const InputDecoration(labelText: 'ISBN'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: categoryCtrl,
                      decoration: const InputDecoration(labelText: 'Category'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: prefixCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Call Number Prefix',
                        hintText: 'e.g. QA76.73 .D37',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        if (endsWithCopyNumber(v)) {
                          return 'Enter the prefix only, without the copy number (c.1)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: copiesCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Initial Physical Copies',
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 1 || n > 50) {
                          return 'Enter 1 to 50';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                await widget.libraryService.addBook(
                  title: titleCtrl.text,
                  author: authorCtrl.text,
                  isbn: isbnCtrl.text,
                  category: categoryCtrl.text,
                  callNumberPrefix: prefixCtrl.text,
                  initialCopies: int.parse(copiesCtrl.text),
                  description: descCtrl.text,
                );
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Save Book'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showBookDetails(BuildContext context, Book book) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return _BookDetailsSheet(
          book: book,
          canManageBooks: _canManageBooks,
          libraryService: widget.libraryService,
        );
      },
    );
  }
}

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader({
    required this.canManageBooks,
    required this.busy,
    required this.onAddBook,
    required this.onExportCsv,
    required this.onExportXlsx,
    required this.onImport,
  });

  final bool canManageBooks;
  final bool busy;
  final VoidCallback onAddBook;
  final VoidCallback onExportCsv;
  final VoidCallback onExportXlsx;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Book Catalog',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Browse titles, real-time copy counts, and call numbers.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (canManageBooks) ...[
          const SizedBox(width: 12),
          PopupMenuButton<String>(
            tooltip: 'Import / Export catalog',
            enabled: !busy,
            icon: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.import_export),
            onSelected: (value) {
              switch (value) {
                case 'export_csv':
                  onExportCsv();
                case 'export_xlsx':
                  onExportXlsx();
                case 'import':
                  onImport();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export_csv', child: Text('Export CSV')),
              PopupMenuItem(
                value: 'export_xlsx',
                child: Text('Export Excel (.xlsx)'),
              ),
              PopupMenuItem(
                value: 'import',
                child: Text('Import CSV / XLSX'),
              ),
            ],
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: onAddBook,
            icon: const Icon(Icons.add),
            label: const Text('Add Book'),
          ),
        ],
      ],
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.onTap,
  });

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasAvailable = book.availableCopies > 0;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        book.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${book.availableCopies}/${book.totalCopies} available',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: hasAvailable ? AppTheme.primary : AppTheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                book.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Call Prefix: ${book.callNumberPrefix}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookDetailsSheet extends StatelessWidget {
  const _BookDetailsSheet({
    required this.book,
    required this.canManageBooks,
    required this.libraryService,
  });

  final Book book;
  final bool canManageBooks;
  final LibraryService libraryService;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              book.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${book.author} • ISBN ${book.isbn}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            if (book.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                book.description,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Physical Copies & Call Numbers',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (canManageBooks)
                  FilledButton.icon(
                    onPressed: () async {
                      final copy = await libraryService.generateCopy(
                        bookId: book.id,
                        callNumberPrefix: book.callNumberPrefix,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Generated call number: ${copy.callNumber}'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Generate Copy'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<BookCopy>>(
              stream: libraryService.watchCopiesForBook(book.id),
              builder: (context, snap) {
                final copies = snap.data ?? const <BookCopy>[];
                if (copies.isEmpty) {
                  return Text(
                    'No physical copies registered yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  );
                }

                return Column(
                  children: copies.map((copy) {
                    final isAvailable = copy.status == CopyStatus.available;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        isAvailable
                            ? Icons.check_circle_outline
                            : Icons.bookmark_outline,
                        color: isAvailable
                            ? AppTheme.primary
                            : AppTheme.secondary,
                      ),
                      title: Text(
                        copy.callNumber,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Copy #${copy.copyNumber} • ${copy.status.label} (${copy.condition})',
                      ),
                      trailing: IconButton(
                        tooltip: 'Copy call number',
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: copy.callNumber),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content:
                                    Text('Copied ${copy.callNumber}'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy, size: 18),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
