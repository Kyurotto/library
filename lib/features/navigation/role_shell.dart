import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/services/auth_service.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';
import 'package:library_app/features/catalog/catalog_view.dart';
import 'package:library_app/features/circulation/borrowings_list_view.dart';
import 'package:library_app/features/circulation/circulation_view.dart';
import 'package:library_app/features/dashboard/dashboard_view.dart';
import 'package:library_app/features/reports/reports_view.dart';

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.summary,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String summary;
}

/// Responsive role-based navigation shell for Student, Librarian, and Library Manager.
class RoleShell extends StatefulWidget {
  const RoleShell({
    super.key,
    required this.user,
    required this.authService,
    required this.libraryService,
  });

  final AppUser user;
  final AuthService authService;
  final LibraryService libraryService;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int _selectedIndex = 0;

  static const Map<UserRole, List<_NavItem>> _destinationsByRole = {
    UserRole.librarian: [
      _NavItem(
        label: 'Dashboard',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        summary: 'Monitor book inventory, active borrowings, and overdue alerts.',
      ),
      _NavItem(
        label: 'Catalog',
        icon: Icons.menu_book_outlined,
        selectedIcon: Icons.menu_book,
        summary: 'Manage books, categories, physical copies, and call numbers.',
      ),
      _NavItem(
        label: 'Circulation',
        icon: Icons.swap_horiz_outlined,
        selectedIcon: Icons.swap_horiz,
        summary: 'Look up physical copies by call number to process borrow or return.',
      ),
      _NavItem(
        label: 'Overdue',
        icon: Icons.schedule_outlined,
        selectedIcon: Icons.schedule,
        summary: 'Review late returns, student records, and due-date reminders.',
      ),
    ],
    UserRole.student: [
      _NavItem(
        label: 'Catalog',
        icon: Icons.search_outlined,
        selectedIcon: Icons.search,
        summary: 'Search library books and check real-time copy availability.',
      ),
      _NavItem(
        label: 'Borrowed',
        icon: Icons.book_outlined,
        selectedIcon: Icons.book,
        summary: 'Track your currently borrowed books and upcoming due dates.',
      ),
      _NavItem(
        label: 'History',
        icon: Icons.history_outlined,
        selectedIcon: Icons.history,
        summary: 'Review your past borrowing and return transactions.',
      ),
      _NavItem(
        label: 'Alerts',
        icon: Icons.notifications_outlined,
        selectedIcon: Icons.notifications,
        summary: 'View due-date reminders and overdue notifications.',
      ),
    ],
    UserRole.libraryManager: [
      _NavItem(
        label: 'Overview',
        icon: Icons.analytics_outlined,
        selectedIcon: Icons.analytics,
        summary: 'Track library-wide circulation KPIs and resource utilization.',
      ),
      _NavItem(
        label: 'Reports',
        icon: Icons.assessment_outlined,
        selectedIcon: Icons.assessment,
        summary: 'Generate daily, weekly, and monthly PDF circulation reports.',
      ),
      _NavItem(
        label: 'Inventory',
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2,
        summary: 'Inspect available versus borrowed copies and popular titles.',
      ),
      _NavItem(
        label: 'Logs',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long,
        summary: 'Audit staff and borrowing activity logs.',
      ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final items = _destinationsByRole[widget.user.role]!;
    final currentIndex = _selectedIndex.clamp(0, items.length - 1);
    final activeItem = items[currentIndex];
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= AppTheme.mobileMax;
    final extendedRail = width >= AppTheme.tabletMax;

    return Scaffold(
      appBar: AppBar(
        title: Text(activeItem.label),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Chip(
              label: Text(widget.user.role.label),
              backgroundColor: AppTheme.primaryLight,
              side: BorderSide.none,
              labelStyle: const TextStyle(
                color: AppTheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Sign out',
            onPressed: widget.authService.signOut,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: items
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: item.label,
                    ),
                  )
                  .toList(),
            ),
      body: Row(
        children: [
          if (useRail) ...[
            NavigationRail(
              selectedIndex: currentIndex,
              extended: extendedRail,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: items
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1, color: AppTheme.border),
          ],
          Expanded(
            child: _buildBody(activeItem),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(_NavItem activeItem) {
    switch (activeItem.label) {
      case 'Dashboard':
      case 'Overview':
        return DashboardView(
          user: widget.user,
          libraryService: widget.libraryService,
        );
      case 'Catalog':
      case 'Inventory':
        return CatalogView(
          user: widget.user,
          libraryService: widget.libraryService,
        );
      case 'Circulation':
        return CirculationView(
          user: widget.user,
          libraryService: widget.libraryService,
        );
      case 'Overdue':
        return BorrowingsListView(
          user: widget.user,
          libraryService: widget.libraryService,
          mode: BorrowingsListMode.overdue,
        );
      case 'Borrowed':
        return BorrowingsListView(
          user: widget.user,
          libraryService: widget.libraryService,
          mode: BorrowingsListMode.studentActive,
        );
      case 'History':
        return BorrowingsListView(
          user: widget.user,
          libraryService: widget.libraryService,
          mode: BorrowingsListMode.studentHistory,
        );
      case 'Alerts':
        return BorrowingsListView(
          user: widget.user,
          libraryService: widget.libraryService,
          mode: BorrowingsListMode.studentAlerts,
        );
      case 'Reports':
        return ReportsView(
          user: widget.user,
          libraryService: widget.libraryService,
        );
      case 'Logs':
        return ReportsView(
          user: widget.user,
          libraryService: widget.libraryService,
          logsOnly: true,
        );
      default:
        return DashboardView(
          user: widget.user,
          libraryService: widget.libraryService,
        );
    }
  }
}
