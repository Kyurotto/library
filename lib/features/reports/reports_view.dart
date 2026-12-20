import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';

/// Circulation analytics and activity logs for Library Managers.
class ReportsView extends StatelessWidget {
  const ReportsView({
    super.key,
    required this.user,
    required this.libraryService,
    this.logsOnly = false,
  });

  final AppUser user;
  final LibraryService libraryService;
  final bool logsOnly;

  String _formatDateTime(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (logsOnly) {
      return _buildLogsView(context, theme);
    }
    return _buildReportsView(context, theme);
  }

  Widget _buildReportsView(BuildContext context, ThemeData theme) {
    return StreamBuilder<List<Book>>(
      stream: libraryService.watchBooks(),
      builder: (context, booksSnap) {
        return StreamBuilder<List<BorrowingRecord>>(
          stream: libraryService.watchBorrowings(),
          builder: (context, borrowSnap) {
            if ((booksSnap.connectionState == ConnectionState.waiting &&
                    !booksSnap.hasData) ||
                (borrowSnap.connectionState == ConnectionState.waiting &&
                    !borrowSnap.hasData)) {
              return const Center(child: CircularProgressIndicator());
            }

            if (booksSnap.hasError || borrowSnap.hasError) {
              return _ErrorCard(
                message:
                    'Unable to load reports: ${booksSnap.error ?? borrowSnap.error}',
              );
            }

            final books = booksSnap.data ?? const <Book>[];
            final borrowings = borrowSnap.data ?? const <BorrowingRecord>[];

            final totalLoans = borrowings.length;
            final returnedLoans = borrowings
                .where((b) => b.status == BorrowingStatus.returned)
                .length;
            final overdueLoans = borrowings.where((b) => b.isOverdue).length;
            final activeLoans = totalLoans - returnedLoans;

            // Group inventory by category.
            final byCategory =
                <String, ({int titles, int total, int available})>{};
            for (final book in books) {
              final prev = byCategory[book.category] ??
                  (titles: 0, total: 0, available: 0);
              byCategory[book.category] = (
                titles: prev.titles + 1,
                total: prev.total + book.totalCopies,
                available: prev.available + book.availableCopies,
              );
            }

            // Rank most borrowed titles.
            final borrowCounts = <String, int>{};
            for (final record in borrowings) {
              borrowCounts[record.bookTitle] =
                  (borrowCounts[record.bookTitle] ?? 0) + 1;
            }
            final topBooks = borrowCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Circulation Reports',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Real-time borrowing summary, category inventory, and popular titles.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (books.isEmpty && borrowings.isEmpty) ...[
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            onPressed: () async {
                              await libraryService.seedSampleData(
                                actorId: user.uid,
                              );
                            },
                            icon: const Icon(Icons.dataset_outlined),
                            label: const Text('Load Sample Data'),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Wrap(
                          spacing: 24,
                          runSpacing: 16,
                          children: [
                            _StatPill(
                              label: 'Total Transactions',
                              value: '$totalLoans',
                            ),
                            _StatPill(
                              label: 'Active Loans',
                              value: '$activeLoans',
                            ),
                            _StatPill(
                              label: 'Returned',
                              value: '$returnedLoans',
                            ),
                            _StatPill(
                              label: 'Overdue',
                              value: '$overdueLoans',
                              highlightError: overdueLoans > 0,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Inventory by Category',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (byCategory.isEmpty)
                              Text(
                                'No books registered yet.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              )
                            else
                              ...byCategory.entries.map((entry) {
                                final s = entry.value;
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text('${s.titles} titles'),
                                  trailing: Text(
                                    '${s.available}/${s.total} available',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Most Borrowed Books',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (topBooks.isEmpty)
                              Text(
                                'No borrowing history yet.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              )
                            else
                              ...topBooks.take(5).map((entry) {
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  trailing: Text(
                                    '${entry.value} loans',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: AppTheme.secondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLogsView(BuildContext context, ThemeData theme) {
    return StreamBuilder<List<ActivityLog>>(
      stream: libraryService.watchActivityLogs(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snap.hasError) {
          return _ErrorCard(
            message: 'Unable to load activity logs: ${snap.error}',
          );
        }

        final logs = snap.data ?? const <ActivityLog>[];

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Activity Logs',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Audit trail of book additions, copy generation, and circulation.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (logs.isEmpty) ...[
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: () async {
                          await libraryService.seedSampleData(
                            actorId: user.uid,
                          );
                        },
                        icon: const Icon(Icons.dataset_outlined),
                        label: const Text('Load Sample Data'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 20),
                Card(
                  child: logs.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              'No activity recorded yet.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: logs.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, color: AppTheme.border),
                          itemBuilder: (context, index) {
                            final log = logs[index];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 6,
                              ),
                              title: Text(
                                '${log.action}: ${log.details}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                _formatDateTime(log.timestamp),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.error,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    this.highlightError = false,
  });

  final String label;
  final String value;
  final bool highlightError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: highlightError ? AppTheme.error : AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
