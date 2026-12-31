import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../data/models/account.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_record.dart';
import '../../providers/app_providers.dart';

Future<void> showTransactionFormModal(
  BuildContext context,
  WidgetRef ref, {
  TransactionRecord? existing,
}) async {
  final isWide = MediaQuery.sizeOf(context).width >= 700;
  if (isWide) {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
          child: TransactionFormView(existing: existing),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.94,
        child: TransactionFormView(existing: existing),
      ),
    );
  }
}

class TransactionFormView extends ConsumerStatefulWidget {
  const TransactionFormView({super.key, this.existing});

  final TransactionRecord? existing;

  @override
  ConsumerState<TransactionFormView> createState() =>
      _TransactionFormViewState();
}

class _TransactionFormViewState extends ConsumerState<TransactionFormView> {
  String _mode = 'expense'; // expense | income | transfer
  final _amountController = TextEditingController();
  final _payeeController = TextEditingController();
  final _noteController = TextEditingController();
  final _labelInputController = TextEditingController();

  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String? _paymentType;
  DateTime _selectedDateTime = DateTime.now();
  List<String> _labels = [];
  bool _showNumpad = false;
  bool _saving = false;

  TransactionRecord? _pairedOutLeg;
  TransactionRecord? _pairedInLeg;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initFromExisting();
  }

  Future<void> _initFromExisting() async {
    final existing = widget.existing;
    if (existing != null) {
      _mode = existing.isTransfer ? 'transfer' : existing.type;
      _amountController.text = existing.amount % 1 == 0
          ? existing.amount.toStringAsFixed(0)
          : existing.amount.toStringAsFixed(2);
      _payeeController.text = existing.payee ?? '';
      _noteController.text = existing.note ?? '';
      _paymentType = existing.paymentType;
      _selectedDateTime = existing.dateTimeLocal;
      _labels = List<String>.from(existing.labelList);
      _categoryId = existing.categoryId;

      if (existing.isTransfer && existing.transferPairId != null) {
        final pair = await ref
            .read(appServicesProvider)
            .transactionDao
            .getTransferPair(existing.transferPairId!);
        for (final leg in pair) {
          if (leg.isTransferOut) _pairedOutLeg = leg;
          if (leg.isTransferIn) _pairedInLeg = leg;
        }
        _accountId = _pairedOutLeg?.accountId ?? existing.accountId;
        _toAccountId = _pairedInLeg?.accountId;
      } else {
        _accountId = existing.accountId;
      }
    }
    if (mounted) {
      setState(() => _initialized = true);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _payeeController.dispose();
    _noteController.dispose();
    _labelInputController.dispose();
    super.dispose();
  }

  double? _evaluateAmountExpression(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    final direct = double.tryParse(cleaned);
    if (direct != null) return direct > 0 ? direct : null;

    // Lightweight arithmetic evaluator for fast numpad entry (+, -, *, /).
    final match = RegExp(r'^(\d+(?:\.\d+)?)([+\-*/])(\d+(?:\.\d+)?)$')
        .firstMatch(cleaned);
    if (match == null) return null;
    final a = double.tryParse(match.group(1)!);
    final op = match.group(2)!;
    final b = double.tryParse(match.group(3)!);
    if (a == null || b == null) return null;
    double result;
    switch (op) {
      case '+':
        result = a + b;
      case '-':
        result = a - b;
      case '*':
        result = a * b;
      case '/':
        if (b == 0) return null;
        result = a / b;
      default:
        return null;
    }
    return result > 0 ? result : null;
  }

  void _onNumpadKey(String key) {
    final text = _amountController.text;
    if (key == 'C') {
      _amountController.clear();
    } else if (key == '⌫') {
      if (text.isNotEmpty) {
        _amountController.text = text.substring(0, text.length - 1);
      }
    } else if (key == '=') {
      final evaluated = _evaluateAmountExpression(text);
      if (evaluated != null) {
        _amountController.text = evaluated % 1 == 0
            ? evaluated.toStringAsFixed(0)
            : evaluated.toStringAsFixed(2);
      }
    } else {
      _amountController.text = '$text$key';
    }
    setState(() {});
  }

  void _addLabel(String raw) {
    final parts = raw
        .split(RegExp(r'[,;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    var changed = false;
    for (final tag in parts) {
      if (!_labels.any((existing) => existing.toLowerCase() == tag.toLowerCase())) {
        _labels.add(tag);
        changed = true;
      }
    }
    if (changed) {
      _labelInputController.clear();
      setState(() {});
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (!mounted) return;
    setState(() {
      _selectedDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _selectedDateTime.hour,
        time?.minute ?? _selectedDateTime.minute,
      );
    });
  }

  Future<void> _save() async {
    final amount = _evaluateAmountExpression(_amountController.text);
    if (amount == null || amount <= 0) {
      _showError('Please enter a valid positive amount.');
      return;
    }
    if (_accountId == null) {
      _showError('Please select an account.');
      return;
    }
    if (_mode == 'transfer') {
      if (_toAccountId == null) {
        _showError('Please select a destination account.');
        return;
      }
      if (_accountId == _toAccountId) {
        _showError('Source and destination accounts must be different.');
        return;
      }
    }

    if (_labelInputController.text.trim().isNotEmpty) {
      _addLabel(_labelInputController.text);
    }

    setState(() => _saving = true);
    try {
      final dao = ref.read(appServicesProvider).transactionDao;
      final dateMs = _selectedDateTime.toUtc().millisecondsSinceEpoch;
      final existing = widget.existing;

      if (_mode == 'transfer') {
        if (existing != null && _pairedOutLeg != null && _pairedInLeg != null) {
          await dao.updateTransferPair(
            outLeg: _pairedOutLeg!,
            inLeg: _pairedInLeg!,
            fromAccountId: _accountId!,
            toAccountId: _toAccountId!,
            amount: amount,
            date: dateMs,
            paymentType: _paymentType,
            note: _noteController.text,
            labels: _labels,
          );
        } else if (existing != null && existing.isTransfer) {
          await dao.update(
            existing.copyWith(
              accountId: _accountId!,
              clearCategoryId: true,
              amount: amount,
              paymentType: _paymentType,
              clearPaymentType: _paymentType == null,
              note: _noteController.text.trim().isEmpty
                  ? null
                  : _noteController.text.trim(),
              clearNote: _noteController.text.trim().isEmpty,
              labels: TransactionRecord.encodeLabels(_labels),
              clearLabels: _labels.isEmpty,
              date: dateMs,
            ),
          );
        } else {
          if (existing != null) {
            await dao.softDelete(existing.id);
          }
          await dao.createTransfer(
            fromAccountId: _accountId!,
            toAccountId: _toAccountId!,
            amount: amount,
            date: dateMs,
            paymentType: _paymentType,
            note: _noteController.text,
            labels: _labels,
          );
        }
      } else {
        if (existing != null && !existing.isTransfer) {
          await dao.update(
            existing.copyWith(
              accountId: _accountId!,
              categoryId: _categoryId,
              clearCategoryId: _categoryId == null,
              amount: amount,
              type: _mode,
              paymentType: _paymentType,
              clearPaymentType: _paymentType == null,
              payee: _payeeController.text.trim().isEmpty
                  ? null
                  : _payeeController.text.trim(),
              clearPayee: _payeeController.text.trim().isEmpty,
              note: _noteController.text.trim().isEmpty
                  ? null
                  : _noteController.text.trim(),
              clearNote: _noteController.text.trim().isEmpty,
              labels: TransactionRecord.encodeLabels(_labels),
              clearLabels: _labels.isEmpty,
              date: dateMs,
            ),
          );
        } else {
          if (existing != null) {
            await dao.softDelete(existing.id);
          }
          await dao.create(
            accountId: _accountId!,
            categoryId: _categoryId,
            amount: amount,
            type: _mode,
            paymentType: _paymentType,
            payee: _payeeController.text,
            note: _noteController.text,
            labels: _labels,
            date: dateMs,
          );
        }
      }

      bumpDataRevision(ref);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _showError('Could not save record: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text(
          existing.isTransfer && existing.transferPairId != null
              ? 'This will soft-delete both legs of the transfer so account balances stay consistent.'
              : 'This transaction will be soft-deleted and synced to your other devices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(appServicesProvider).transactionDao.softDelete(existing.id);
    bumpDataRevision(ref);
    if (mounted) Navigator.of(context).pop();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final finance = context.financeColors;

    final accounts = accountsAsync.valueOrNull ?? const <Account>[];
    final allCategories = categoriesAsync.valueOrNull ?? const <Category>[];

    if (_initialized && _accountId == null && accounts.isNotEmpty) {
      _accountId = accounts.first.id;
    }
    if (_initialized &&
        _mode == 'transfer' &&
        _toAccountId == null &&
        accounts.length > 1) {
      _toAccountId =
          accounts.firstWhere((a) => a.id != _accountId, orElse: () => accounts.first).id;
    }

    final relevantCategories = allCategories
        .where((c) => c.type == (_mode == 'income' ? 'income' : 'expense'))
        .toList(growable: false);

    // Build flat ordered display list: parent followed by indented subcategories.
    final orderedCategories = <({Category category, bool isChild})>[];
    final parents = relevantCategories.where((c) => !c.isSubcategory).toList();
    final childrenByParent = <String, List<Category>>{};
    for (final c in relevantCategories.where((c) => c.isSubcategory)) {
      childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
    }
    for (final p in parents) {
      orderedCategories.add((category: p, isChild: false));
      for (final ch in childrenByParent[p.id] ?? const <Category>[]) {
        orderedCategories.add((category: ch, isChild: true));
      }
    }
    final validCatIds = orderedCategories.map((e) => e.category.id).toSet();
    final selectedCatId =
        _categoryId != null && validCatIds.contains(_categoryId)
            ? _categoryId
            : null;

    final accentColor = _mode == 'income'
        ? finance.income
        : _mode == 'transfer'
            ? finance.transfer
            : finance.expense;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
          child: Row(
            children: [
              Text(
                widget.existing == null ? 'New Transaction' : 'Edit Transaction',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const Spacer(),
              if (widget.existing != null)
                IconButton(
                  tooltip: 'Delete',
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: _delete,
                ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: !_initialized
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'expense',
                            label: Text('Expense'),
                            icon: Icon(Icons.north_east_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: 'income',
                            label: Text('Income'),
                            icon: Icon(Icons.south_west_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: 'transfer',
                            label: Text('Transfer'),
                            icon: Icon(Icons.swap_horiz_rounded, size: 16),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (set) {
                          setState(() {
                            _mode = set.first;
                            _categoryId = null;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      if (accounts.isEmpty)
                        Card(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              'No accounts exist yet. Create an account in the Accounts tab first.',
                            ),
                          ),
                        ),
                      TextField(
                        controller: _amountController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount',
                          prefixText: '${AppConstants.currencySymbols['INR']} ',
                          suffixIcon: IconButton(
                            tooltip: 'Toggle quick keypad',
                            icon: Icon(
                              _showNumpad
                                  ? Icons.keyboard_hide_outlined
                                  : Icons.dialpad_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _showNumpad = !_showNumpad),
                          ),
                        ),
                      ),
                      if (_showNumpad) ...[
                        const SizedBox(height: 10),
                        _QuickNumpad(onKey: _onNumpadKey),
                      ],
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        key: ValueKey('tx-acc-$_mode-${_accountId ?? 'none'}-${accounts.length}'),
                        initialValue: _accountId != null &&
                                accounts.any((a) => a.id == _accountId)
                            ? _accountId
                            : null,
                        decoration: InputDecoration(
                          labelText: _mode == 'transfer'
                              ? 'From Account'
                              : 'Account',
                          prefixIcon:
                              const Icon(Icons.account_balance_outlined),
                        ),
                        items: [
                          for (final a in accounts)
                            DropdownMenuItem(
                              value: a.id,
                              child: Text('${a.name} (${a.currency})'),
                            ),
                        ],
                        onChanged: (val) => setState(() => _accountId = val),
                      ),
                      if (_mode == 'transfer') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey('tx-to-acc-${_toAccountId ?? 'none'}-${accounts.length}'),
                          initialValue: _toAccountId != null &&
                                  accounts.any((a) => a.id == _toAccountId)
                              ? _toAccountId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'To Account',
                            prefixIcon: Icon(Icons.login_rounded),
                          ),
                          items: [
                            for (final a in accounts)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text('${a.name} (${a.currency})'),
                              ),
                          ],
                          onChanged: (val) =>
                              setState(() => _toAccountId = val),
                        ),
                      ] else ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String?>(
                          key: ValueKey('tx-cat-$_mode-${selectedCatId ?? 'none'}'),
                          initialValue: selectedCatId,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('Uncategorized'),
                            ),
                            for (final item in orderedCategories)
                              DropdownMenuItem(
                                value: item.category.id,
                                child: Text(
                                  item.isChild
                                      ? '  ↳ ${item.category.name}'
                                      : item.category.name,
                                ),
                              ),
                          ],
                          onChanged: (val) =>
                              setState(() => _categoryId = val),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              key: ValueKey('tx-pay-${_paymentType ?? 'none'}'),
                              initialValue: _paymentType != null &&
                                      AppConstants.paymentTypes
                                          .contains(_paymentType)
                                  ? _paymentType
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Payment Type',
                                prefixIcon: Icon(Icons.payment_outlined),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('None'),
                                ),
                                for (final p in AppConstants.paymentTypes)
                                  DropdownMenuItem(value: p, child: Text(p)),
                              ],
                              onChanged: (val) =>
                                  setState(() => _paymentType = val),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _pickDateTime,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Date & Time',
                                  prefixIcon: Icon(Icons.event_outlined),
                                ),
                                child: Text(
                                  DateFormat('d MMM y, HH:mm')
                                      .format(_selectedDateTime),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_mode != 'transfer') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _payeeController,
                          decoration: const InputDecoration(
                            labelText: 'Payee / Merchant (optional)',
                            prefixIcon: Icon(Icons.storefront_outlined),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _noteController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _labelInputController,
                        onSubmitted: _addLabel,
                        decoration: InputDecoration(
                          labelText: 'Labels / Tags',
                          hintText: 'Add tag and press Enter (comma separated)',
                          prefixIcon: const Icon(Icons.label_outline),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.add),
                            onPressed: () =>
                                _addLabel(_labelInputController.text),
                          ),
                        ),
                      ),
                      if (_labels.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in _labels)
                              InputChip(
                                label: Text('#$tag'),
                                onDeleted: () =>
                                    setState(() => _labels.remove(tag)),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving || accounts.isEmpty ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(widget.existing == null ? 'Save' : 'Update'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickNumpad extends StatelessWidget {
  const _QuickNumpad({required this.onKey});

  final ValueChanged<String> onKey;

  static const _rows = [
    ['7', '8', '9', '/'],
    ['4', '5', '6', '*'],
    ['1', '2', '3', '-'],
    ['.', '0', '⌫', '+'],
    ['C', '='],
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          for (final row in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  for (final key in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => onKey(key),
                          child: Text(
                            key,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
