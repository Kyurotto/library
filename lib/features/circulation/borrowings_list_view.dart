import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';

/// Display mode for [BorrowingsListView].
enum BorrowingsListMode {
  overdue('Overdue Books', 'Monitor late returns and follow up with borrowers.'),
  studentActive('My Borrowed Books', 'Track your active loans and return due dates.'),
  studentHistory('Borrowing History', 'Review your completed book return transactions.'),
  studentAlerts('Due-Date Alerts', 'Upcoming due dates and overdue reminders.');

  const BorrowingsListMode(this.title, this.subtitle);

  final String title;
  final String subtitle;
}

/// Reusable list view for Overdue Monitoring, Student Borrowed/History, and Alerts.
class BorrowingsListView extends StatelessWidget {
  const BorrowingsListView({
    super.key,
    required this.user,
    required this.libraryService,
    required this.mode,
  });

  final AppUser user;
  final LibraryService libraryService;
  final BorrowingsListMode mode;

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  List<BorrowingRecord> _filter(List<BorrowingRecord> all) {
    switch (mode) {
      case BorrowingsListMode.overdue:
        return all.where((b) => b.isOverdue).toList();
      case BorrowingsListMode.studentActive:
        return all.where((b) => b.status != BorrowingStatus.returned).toList();
      case BorrowingsListMode.studentHistory:
        return all.where((b) => b.status == BorrowingStatus.returned).toList();
      case BorrowingsListMode.studentAlerts:
        return all.where((b) {
          if (b.status == BorrowingStatus.returned) return false;
          final daysLeft = b.dueDate.difference(DateTime.now()).inDays;
          return b.isOverdue || daysLeft <= 3 || b.loanDays > 7;
        }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLibrarian = user.role == UserRole.librarian;

    return StreamBuilder<List<BorrowingRecord>>(
      stream: libraryService.watchBorrowings(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = _filter(snap.data ?? const <BorrowingRecord>[]);

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  mode.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  mode.subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                if (items.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          'No records in this view.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Card(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppTheme.border),
                      itemBuilder: (context, index) {
                        final record = items[index];
                        final isOverdue = record.isOverdue;
                        final isLongLoan = record.loanDays > 7;
                        final statusColor =
                            record.status == BorrowingStatus.returned
                                ? AppTheme.primary
                                : isOverdue ||
                                        (mode == BorrowingsListMode.studentAlerts &&
                                            isLongLoan)
                                    ? AppTheme.error
                                    : AppTheme.secondary;
                        final statusText =
                            record.status == BorrowingStatus.returned
                                ? 'Returned ${_formatDate(record.returnedAt ?? record.dueDate)}'
                                : isOverdue
                                    ? 'Overdue by ${record.daysOverdue}d'
                                    : mode == BorrowingsListMode.studentAlerts &&
                                            isLongLoan
                                        ? 'Return by ${_formatDate(record.dueDate)} (${record.loanDays}d loan)'
                                        : 'Due ${_formatDate(record.dueDate)}';

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          title: Text(
                            record.bookTitle,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${record.callNumber} • ${record.studentName} (${record.studentId}) • ${record.loanDays}d loan',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.background,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Text(
                                  statusText,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: statusColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (isLibrarian &&
                                  mode == BorrowingsListMode.overdue) ...[
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () async {
                                    await libraryService.returnCopy(
                                      callNumber: record.callNumber,
                                      librarianId: user.uid,
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Returned ${record.callNumber}',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  child: const Text('Mark Returned'),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
