import 'package:material_ui/material_ui.dart';
import 'package:library_app/core/models/app_user.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/services/library_service.dart';
import 'package:library_app/core/theme/app_theme.dart';
import 'package:library_app/features/circulation/call_number_scanner_modal.dart';

/// Librarian circulation desk for borrowing and returning copies by call number.
class CirculationView extends StatefulWidget {
  const CirculationView({
    super.key,
    required this.user,
    required this.libraryService,
  });

  final AppUser user;
  final LibraryService libraryService;

  @override
  State<CirculationView> createState() => _CirculationViewState();
}

class _CirculationViewState extends State<CirculationView> {
  final _callNumberCtrl = TextEditingController();
  final _studentIdCtrl = TextEditingController();
  final _studentNameCtrl = TextEditingController();

  bool _isBorrowMode = true;
  bool _submitting = false;
  int _loanDays = 7;
  String _returnCondition = 'Good';
  BookCopy? _lookedUpCopy;
  String? _lookupMessage;
  BorrowingRecord? _lastBorrow;

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  @override
  void dispose() {
    _callNumberCtrl.dispose();
    _studentIdCtrl.dispose();
    _studentNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookupCopy() async {
    final code = _callNumberCtrl.text.trim();
    if (code.isEmpty) {
      setState(() {
        _lookedUpCopy = null;
        _lookupMessage = 'Enter a call number to look up a physical copy.';
      });
      return;
    }

    final copy = await widget.libraryService.findCopyByCallNumber(code);
    final book = copy == null
        ? await widget.libraryService.findBookForCallNumber(code)
        : null;
    if (!mounted) return;
    setState(() {
      _lookedUpCopy = copy;
      _lookupMessage = copy != null
          ? '${copy.callNumber} — ${copy.status.label} (${copy.condition})'
          : book != null
              ? 'No physical copy matches "$code". "${book.title}" is in Catalog (prefix ${book.callNumberPrefix}) — generate a copy in Catalog.'
              : 'No physical copy found for "$code". Add the book copy in Catalog first.';
    });
  }

  Future<void> _scanCopyLabel() async {
    final scanned = await CallNumberScannerModal.scan(context);
    if (scanned == null || scanned.isEmpty || !mounted) return;
    _callNumberCtrl.text = scanned.trim();
    await _lookupCopy();
  }

  Future<void> _submit() async {
    final callNumber = _callNumberCtrl.text.trim();
    if (callNumber.isEmpty) {
      _showSnack('Please enter a call number.');
      return;
    }
    if (_isBorrowMode &&
        (_studentIdCtrl.text.trim().isEmpty ||
            _studentNameCtrl.text.trim().isEmpty)) {
      _showSnack('Please enter both Student ID and Student Name.');
      return;
    }

    setState(() => _submitting = true);
    try {
      if (_isBorrowMode) {
        final now = DateTime.now();
        final due = now.add(Duration(days: _loanDays));
        if (_loanDays > 7) {
          final proceed = await _confirmLongLoan(due);
          if (!proceed) return;
        }
        await widget.libraryService.borrowCopy(
          callNumber: callNumber,
          studentId: _studentIdCtrl.text,
          studentName: _studentNameCtrl.text,
          librarianId: widget.user.uid,
          loanDays: _loanDays,
        );
        if (!mounted) return;
        setState(() {
          _lastBorrow = BorrowingRecord(
            id: '',
            bookId: _lookedUpCopy?.bookId ?? '',
            bookTitle: '',
            copyId: _lookedUpCopy?.id ?? '',
            callNumber: callNumber,
            studentId: _studentIdCtrl.text.trim(),
            studentName: _studentNameCtrl.text.trim(),
            borrowedAt: now,
            dueDate: due,
            status: BorrowingStatus.active,
          );
        });
        _showSnack('Borrowed $callNumber successfully.');
      } else {
        await widget.libraryService.returnCopy(
          callNumber: callNumber,
          librarianId: widget.user.uid,
          conditionOnReturn: _returnCondition,
        );
        _showSnack('Returned $callNumber ($_returnCondition).');
      }
      await _lookupCopy();
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _confirmLongLoan(DateTime due) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Loan longer than 7 days'),
        content: Text(
          'This loan is $_loanDays days. The student must return the book by ${_formatDate(due)}. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm Borrow'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Circulation Desk',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Look up physical copies by call number to process borrowing or returns.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= AppTheme.tabletMax;
                final formCard = _buildTransactionCard(theme);
                final activeCard = _buildActiveLoansCard(theme);

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: formCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 6, child: activeCard),
                    ],
                  );
                }

                return Column(
                  children: [
                    formCard,
                    const SizedBox(height: 20),
                    activeCard,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.outbox_outlined),
                  label: Text('Borrow'),
                ),
                ButtonSegment<bool>(
                  value: false,
                  icon: Icon(Icons.move_to_inbox_outlined),
                  label: Text('Return'),
                ),
              ],
              selected: {_isBorrowMode},
              onSelectionChanged: (sel) {
                setState(() {
                  _isBorrowMode = sel.first;
                  _lastBorrow = null;
                });
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _callNumberCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Copy Call Number',
                      hintText: 'e.g. QA76.76 .M37 C.2',
                    ),
                    onSubmitted: (_) => _lookupCopy(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _lookupCopy,
                  child: const Text('Lookup'),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Scan copy label',
                  onPressed: _scanCopyLabel,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ],
            ),
            if (_lookupMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  _lookupMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _lookedUpCopy == null
                        ? AppTheme.error
                        : AppTheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_isBorrowMode) ...[
              TextField(
                controller: _studentIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Student ID',
                  hintText: 'e.g. 2024-00123',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _studentNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Student Full Name',
                  hintText: 'e.g. Maria Santos',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _loanDays,
                decoration: const InputDecoration(labelText: 'Loan Duration'),
                items: const [
                  DropdownMenuItem(value: 3, child: Text('3 days')),
                  DropdownMenuItem(value: 7, child: Text('7 days (Standard)')),
                  DropdownMenuItem(value: 14, child: Text('14 days')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _loanDays = v);
                },
              ),
            ] else ...[
              DropdownButtonFormField<String>(
                initialValue: _returnCondition,
                decoration:
                    const InputDecoration(labelText: 'Condition on Return'),
                items: const [
                  DropdownMenuItem(value: 'Good', child: Text('Good')),
                  DropdownMenuItem(value: 'Damaged', child: Text('Damaged')),
                  DropdownMenuItem(value: 'Lost', child: Text('Lost')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _returnCondition = v);
                },
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(
                _submitting
                    ? 'Processing...'
                    : _isBorrowMode
                        ? 'Confirm Borrow'
                        : 'Confirm Return',
              ),
            ),
            if (_isBorrowMode && _lastBorrow != null) ...[
              const SizedBox(height: 16),
              _buildBorrowSummary(theme, _lastBorrow!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBorrowSummary(ThemeData theme, BorrowingRecord record) {
    final now = DateTime.now();
    final isOverdue = now.isAfter(record.dueDate);
    final daysLeft = record.dueDate.difference(now).inDays;
    final statusText = isOverdue
        ? 'Overdue by ${record.daysOverdue} day(s)'
        : 'On time — $daysLeft day(s) left';
    final statusColor = isOverdue ? AppTheme.error : AppTheme.primary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Borrow Confirmed',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${record.callNumber} • ${record.studentName} (${record.studentId})',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Loan duration: ${record.loanDays} days • Due: ${_formatDate(record.dueDate)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            statusText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveLoansCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active Borrowings',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<BorrowingRecord>>(
              stream: widget.libraryService.watchBorrowings(),
              builder: (context, snap) {
                final active = (snap.data ?? const <BorrowingRecord>[])
                    .where((b) => b.status != BorrowingStatus.returned)
                    .toList();

                if (active.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No active borrowings right now.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: active.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppTheme.border),
                  itemBuilder: (context, index) {
                    final record = active[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      title: Text(
                        record.bookTitle,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${record.callNumber} • ${record.studentName} (${record.studentId})',
                      ),
                      trailing: TextButton(
                        onPressed: () {
                          setState(() {
                            _isBorrowMode = false;
                            _callNumberCtrl.text = record.callNumber;
                          });
                          _lookupCopy();
                        },
                        child: const Text('Select Return'),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
