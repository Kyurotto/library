import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';

/// Responsive inventory and circulation overview for Librarians and Library Managers.
class DashboardView extends StatelessWidget {
  const DashboardView({
    super.key,
    required this.user,
    required this.libraryService,
  });

  final AppUser user;
  final LibraryService libraryService;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: libraryService.watchBooks(),
      builder: (context, booksSnap) {
        return StreamBuilder<List<BorrowingRecord>>(
          stream: libraryService.watchBorrowings(),
          builder: (context, borrowSnap) {
            if (booksSnap.connectionState == ConnectionState.waiting &&
                !booksSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final books = booksSnap.data ?? const <Book>[];
            final borrowings = borrowSnap.data ?? const <BorrowingRecord>[];

            final totalTitles = books.length;
            final totalCopies =
                books.fold<int>(0, (sum, b) => sum + b.totalCopies);
            final availableCopies =
                books.fold<int>(0, (sum, b) => sum + b.availableCopies);
            final activeLoans = borrowings
                .where((b) => b.status != BorrowingStatus.returned)
                .length;
            final overdueLoans = borrowings.where((b) => b.isOverdue).length;

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    _DashboardHeader(user: user),
                    const SizedBox(height: 20),
                    _KpiGrid(
                      totalTitles: totalTitles,
                      availableCopies: availableCopies,
                      totalCopies: totalCopies,
                      activeLoans: activeLoans,
                      overdueLoans: overdueLoans,
                    ),
                    const SizedBox(height: 24),
                    _RecentTransactionsCard(borrowings: borrowings),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Library Overview',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Signed in as ${user.displayName} (${user.role.label})',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({
    required this.totalTitles,
    required this.availableCopies,
    required this.totalCopies,
    required this.activeLoans,
    required this.overdueLoans,
  });

  final int totalTitles;
  final int availableCopies;
  final int totalCopies;
  final int activeLoans;
  final int overdueLoans;

  @override
  Widget build(BuildContext context) {
    final items = [
      _KpiItem(
        label: 'Registered Titles',
        value: '$totalTitles',
        caption: '$totalCopies physical copies',
        icon: Icons.menu_book_outlined,
        accent: AppTheme.primary,
        accentBg: AppTheme.primaryLight,
      ),
      _KpiItem(
        label: 'Available Copies',
        value: '$availableCopies',
        caption: 'Ready for borrowing',
        icon: Icons.check_circle_outline,
        accent: AppTheme.primary,
        accentBg: AppTheme.primaryLight,
      ),
      _KpiItem(
        label: 'Active Borrowings',
        value: '$activeLoans',
        caption: 'Currently checked out',
        icon: Icons.swap_horiz_outlined,
        accent: AppTheme.secondary,
        accentBg: AppTheme.background,
      ),
      _KpiItem(
        label: 'Overdue Books',
        value: '$overdueLoans',
        caption: overdueLoans == 0 ? 'All loans on time' : 'Needs follow-up',
        icon: Icons.schedule_outlined,
        accent: overdueLoans > 0 ? AppTheme.error : AppTheme.textSecondary,
        accentBg: AppTheme.background,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= AppTheme.tabletMax
            ? 4
            : width >= AppTheme.mobileMax
                ? 2
                : 1;
        const spacing = 16.0;
        final cardWidth = (width - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (item) => SizedBox(
                  width: cardWidth,
                  child: _KpiCard(item: item),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.label,
    required this.value,
    required this.caption,
    required this.icon,
    required this.accent,
    required this.accentBg,
  });

  final String label;
  final String value;
  final String caption;
  final IconData icon;
  final Color accent;
  final Color accentBg;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.item});

  final _KpiItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: item.accentBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(item.icon, size: 20, color: item.accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              item.value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.caption,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentTransactionsCard extends StatelessWidget {
  const _RecentTransactionsCard({required this.borrowings});

  final List<BorrowingRecord> borrowings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = borrowings.take(6).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent Circulation Activity',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            if (recent.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No borrowing transactions recorded yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: recent.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: AppTheme.border),
                itemBuilder: (context, index) {
                  final record = recent[index];
                  final isReturned =
                      record.status == BorrowingStatus.returned;
                  final isOverdue = record.isOverdue;
                  final statusLabel = isReturned
                      ? 'Returned'
                      : isOverdue
                          ? 'Overdue (${record.daysOverdue}d)'
                          : 'Active';
                  final statusColor = isReturned
                      ? AppTheme.primary
                      : isOverdue
                          ? AppTheme.error
                          : AppTheme.secondary;

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    title: Text(
                      record.bookTitle,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${record.studentName} (${record.studentId}) — ${record.callNumber}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    trailing: Container(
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
                        statusLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
