import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/currency_formatter.dart';
import '../../core/theme.dart';
import '../../data/models/account.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_record.dart';
import '../../providers/app_providers.dart';
import 'category_picker_sheet.dart';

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
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 790),
          child: TransactionFormView(existing: existing, isDialog: true),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.94,
        child: TransactionFormView(existing: existing, isDialog: false),
      ),
    );
  }
}

class TransactionFormView extends ConsumerStatefulWidget {
  const TransactionFormView({
    super.key,
    this.existing,
    this.isDialog = false,
  });

  final TransactionRecord? existing;
  final bool isDialog;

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

  static final _operators = RegExp(r'[+\-*/]');

  bool _isExpression(String raw) {
    final cleaned = raw
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .replaceAll('×', '*')
        .replaceAll('÷', '/');
    if (cleaned.isEmpty) return false;
    return _operators.hasMatch(cleaned.substring(cleaned.startsWith('-') ? 1 : 0));
  }

  /// Evaluates chained arithmetic expressions (e.g. `100+50+25`, `2*30-10`,
  /// `500/4+20.5`) with standard operator precedence (`*`/`/` before `+`/`-`).
  double? _evaluateAmountExpression(String raw, {bool requirePositive = true}) {
    var cleaned = raw
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .replaceAll('×', '*')
        .replaceAll('÷', '/');
    // Trim any trailing operator so pressing `=` on `100+50+` still evaluates.
    while (cleaned.isNotEmpty &&
        const ['+', '-', '*', '/'].contains(cleaned[cleaned.length - 1])) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.isEmpty) return null;

    final direct = double.tryParse(cleaned);
    if (direct != null) {
      if (!direct.isFinite) return null;
      return (!requirePositive || direct > 0) ? direct : null;
    }

    final result = _ArithmeticParser(cleaned).parse();
    if (result == null || !result.isFinite) return null;
    return (!requirePositive || result > 0) ? result : null;
  }

  String _formatEvaluatedAmount(double value) {
    // Round tiny floating-point noise like 0.30000000000000004.
    final rounded = (value * 100).round() / 100;
    if (rounded == rounded.truncateToDouble()) {
      return rounded.toStringAsFixed(0);
    }
    final fixed = rounded.toStringAsFixed(2);
    return fixed.endsWith('0') ? fixed.substring(0, fixed.length - 1) : fixed;
  }

  void _setAmountText(String next) {
    _amountController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _onNumpadKey(String key) {
    final text = _amountController.text;
    const ops = ['+', '-', '*', '/'];

    if (key == 'C') {
      _setAmountText('');
    } else if (key == '⌫') {
      if (text.isNotEmpty) {
        _setAmountText(text.substring(0, text.length - 1));
      }
    } else if (key == '=') {
      final evaluated = _evaluateAmountExpression(text, requirePositive: false);
      if (evaluated != null) {
        _setAmountText(_formatEvaluatedAmount(evaluated));
      }
    } else if (ops.contains(key)) {
      if (text.isEmpty) {
        if (key == '-') _setAmountText('-');
      } else if (ops.contains(text[text.length - 1])) {
        // Replace duplicate trailing operator instead of creating `100++`.
        _setAmountText('${text.substring(0, text.length - 1)}$key');
      } else {
        _setAmountText('$text$key');
      }
    } else if (key == '.') {
      final parts = text.split(_operators);
      final currentNumber = parts.isNotEmpty ? parts.last : '';
      if (!currentNumber.contains('.')) {
        _setAmountText(
          currentNumber.isEmpty ? '${text}0.' : '$text.',
        );
      }
    } else {
      _setAmountText('$text$key');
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
      if (!_labels
          .any((existing) => existing.toLowerCase() == tag.toLowerCase())) {
        _labels.add(tag);
        changed = true;
      }
    }
    if (changed) {
      _labelInputController.clear();
      setState(() {});
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _setQuickDate(DateTime day) {
    setState(() {
      _selectedDateTime = DateTime(
        day.year,
        day.month,
        day.day,
        _selectedDateTime.hour,
        _selectedDateTime.minute,
      );
    });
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

  Future<void> _pickCategory() async {
    final result = await showCategoryPickerModal(
      context,
      type: _mode == 'income' ? 'income' : 'expense',
      selectedCategoryId: _categoryId,
      emptyOptionLabel: 'Uncategorized',
      title: _mode == 'income' ? 'Income Category' : 'Expense Category',
    );
    if (result != null && mounted) {
      setState(() => _categoryId = result.categoryId);
    }
  }

  Future<void> _pickAccountModal({
    required List<Account> accounts,
    required bool isDestination,
  }) async {
    final currentId = isDestination ? _toAccountId : _accountId;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                isDestination ? 'Select Destination Account' : 'Select Account',
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final acc in accounts) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: acc.id == currentId
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: 0.4),
                      width: acc.id == currentId ? 1.8 : 1,
                    ),
                  ),
                  tileColor: acc.id == currentId
                      ? scheme.primaryContainer.withValues(alpha: 0.45)
                      : scheme.surfaceContainerLow,
                  leading: CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Icon(
                      AppConstants.accountTypeIcons[acc.type] ??
                          Icons.wallet_outlined,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    acc.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${AppConstants.accountTypeLabels[acc.type] ?? acc.type} · ${acc.currency}',
                  ),
                  trailing: acc.id == currentId
                      ? Icon(
                          Icons.check_outlined,
                          size: 18,
                          color: scheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(ctx).pop(acc.id),
                ),
              ),
            ],
          ],
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        if (isDestination) {
          _toAccountId = picked;
        } else {
          _accountId = picked;
        }
      });
    }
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
    final labelsAsync = ref.watch(allLabelsProvider);
    final finance = context.financeColors;
    final scheme = Theme.of(context).colorScheme;

    final accounts = accountsAsync.valueOrNull ?? const <Account>[];
    final allCategories = categoriesAsync.valueOrNull ?? const <Category>[];
    final existingLabels = labelsAsync.valueOrNull ?? const <String>[];
    final categoriesById = <String, Category>{
      for (final c in allCategories) c.id: c,
    };

    if (_initialized && _accountId == null && accounts.isNotEmpty) {
      _accountId = accounts.first.id;
    }
    if (_initialized &&
        _mode == 'transfer' &&
        _toAccountId == null &&
        accounts.length > 1) {
      _toAccountId = accounts
          .firstWhere(
            (a) => a.id != _accountId,
            orElse: () => accounts.first,
          )
          .id;
    }

    final selectedAccount = accounts.cast<Account?>().firstWhere(
          (a) => a?.id == _accountId,
          orElse: () => null,
        );
    final selectedToAccount = accounts.cast<Account?>().firstWhere(
          (a) => a?.id == _toAccountId,
          orElse: () => null,
        );
    final activeCurrency =
        selectedAccount?.currency ?? AppConstants.defaultCurrency;
    final currencySymbol = CurrencyFormatter.symbolFor(activeCurrency);

    final selectedCategory =
        _categoryId != null ? categoriesById[_categoryId!] : null;
    final selectedParentCategory = selectedCategory?.parentId != null
        ? categoriesById[selectedCategory!.parentId!]
        : null;

    final accentColor = _mode == 'income'
        ? finance.income
        : _mode == 'transfer'
            ? finance.transfer
            : finance.expense;

    final modeLabel = _mode == 'income'
        ? 'Income'
        : _mode == 'transfer'
            ? 'Transfer'
            : 'Expense';

    final liveEvaluated = _isExpression(_amountController.text)
        ? _evaluateAmountExpression(_amountController.text)
        : null;

    final now = DateTime.now();
    final isToday = _isSameDay(_selectedDateTime, now);
    final isYesterday =
        _isSameDay(_selectedDateTime, now.subtract(const Duration(days: 1)));

    final suggestedLabels = existingLabels
        .where(
          (t) => !_labels.any((l) => l.toLowerCase() == t.toLowerCase()),
        )
        .take(8)
        .toList(growable: false);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // Header
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              widget.isDialog ? AppSpacing.md : AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Text(
                  widget.existing == null ? 'Add record' : 'Edit record',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                if (widget.existing != null)
                  IconButton(
                    tooltip: 'Delete',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: scheme.error,
                    ),
                    onPressed: _delete,
                  ),
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_outlined, size: 19),
                ),
              ],
            ),
          ),

          // Scrollable Form Body
          Expanded(
            child: !_initialized
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Flat Mode Switcher + Amount Card
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              children: [
                                _ModeToggleBar(
                                  selectedMode: _mode,
                                  onChanged: (nextMode) {
                                    if (_mode == nextMode) return;
                                    setState(() {
                                      _mode = nextMode;
                                      _categoryId = null;
                                    });
                                  },
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Stack(
                                  alignment: Alignment.centerRight,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 40,
                                      ),
                                      child: TextField(
                                        controller: _amountController,
                                        textAlign: TextAlign.center,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(
                                          decimal: true,
                                        ),
                                        onChanged: (value) {
                                          if (value.endsWith('=')) {
                                            final expr = value.substring(
                                              0,
                                              value.length - 1,
                                            );
                                            final evaluated =
                                                _evaluateAmountExpression(
                                              expr,
                                              requirePositive: false,
                                            );
                                            _setAmountText(
                                              evaluated != null
                                                  ? _formatEvaluatedAmount(
                                                      evaluated,
                                                    )
                                                  : expr,
                                            );
                                          }
                                          setState(() {});
                                        },
                                        onSubmitted: (_) {
                                          if (_isExpression(
                                            _amountController.text,
                                          )) {
                                            _onNumpadKey('=');
                                          }
                                        },
                                        style: TextStyle(
                                          fontSize: 36,
                                          height: 1.15,
                                          fontWeight: FontWeight.w700,
                                          color: accentColor,
                                          letterSpacing: -0.8,
                                          fontFeatures: kTabularFigures,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: '0',
                                          hintStyle: TextStyle(
                                            color: scheme.outline,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          prefixText: '$currencySymbol ',
                                          prefixStyle: TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w600,
                                            color: accentColor.withValues(
                                              alpha: 0.75,
                                            ),
                                          ),
                                          filled: false,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            vertical: AppSpacing.xs + 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: _showNumpad
                                          ? 'Hide calculator'
                                          : 'Calculator',
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor: _showNumpad
                                            ? scheme.primaryContainer
                                            : scheme.surfaceContainerLow,
                                        foregroundColor: _showNumpad
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppRadii.sm,
                                          ),
                                        ),
                                      ),
                                      icon: Icon(
                                        _showNumpad
                                            ? Icons.keyboard_hide_outlined
                                            : Icons.calculate_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => setState(
                                        () => _showNumpad = !_showNumpad,
                                      ),
                                    ),
                                  ],
                                ),
                                if (liveEvaluated != null) ...[
                                  const SizedBox(height: AppSpacing.xxs),
                                  Text(
                                    '= ${CurrencyFormatter.format(liveEvaluated, currency: activeCurrency)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: accentColor,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: kTabularFigures,
                                        ),
                                  ),
                                ],
                                if (_showNumpad) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  _QuickNumpad(
                                    accentColor: accentColor,
                                    onKey: _onNumpadKey,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: AppSpacing.lg),

                        // Warning if no accounts
                        if (accounts.isEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: finance.expenseContainer,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                              border: Border.all(
                                color: scheme.error.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 18,
                                  color: scheme.error,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Create an account first to save records.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: scheme.error),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],

                        // 2. Account & Category Section (grouped card)
                        if (accounts.isNotEmpty) ...[
                          _SectionLabel(
                            label: _mode == 'transfer' ? 'Accounts' : 'Account',
                          ),
                          const SizedBox(height: 6),
                          if (_mode == 'transfer')
                            _TransferAccountsCard(
                              fromAccount: selectedAccount,
                              toAccount: selectedToAccount,
                              onPickFrom: () => _pickAccountModal(
                                accounts: accounts,
                                isDestination: false,
                              ),
                              onPickTo: () => _pickAccountModal(
                                accounts: accounts,
                                isDestination: true,
                              ),
                              onSwap: () {
                                setState(() {
                                  final tmp = _accountId;
                                  _accountId = _toAccountId;
                                  _toAccountId = tmp;
                                });
                              },
                            )
                          else if (accounts.length <= 5)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final acc in accounts) ...[
                                    _AccountChip(
                                      account: acc,
                                      selected: acc.id == _accountId,
                                      onTap: () =>
                                          setState(() => _accountId = acc.id),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            )
                          else
                            _SelectorTile(
                              leading: CircleAvatar(
                                radius: 19,
                                backgroundColor: scheme.primaryContainer,
                                foregroundColor: scheme.onPrimaryContainer,
                                child: Icon(
                                  AppConstants.accountTypeIcons[
                                          selectedAccount?.type] ??
                                      Icons.account_balance_outlined,
                                  size: 19,
                                ),
                              ),
                              label: 'Account',
                              value: selectedAccount != null
                                  ? '${selectedAccount.name} (${selectedAccount.currency})'
                                  : 'Select account',
                              onTap: () => _pickAccountModal(
                                accounts: accounts,
                                isDestination: false,
                              ),
                            ),
                        ],

                        // 3. Friendly Category & Subcategory Picker Trigger
                        if (_mode != 'transfer') ...[
                          const SizedBox(height: 16),
                          const _SectionLabel(label: 'Category'),
                          const SizedBox(height: 6),
                          _CategorySelectorCard(
                            category: selectedCategory,
                            parentCategory: selectedParentCategory,
                            onTap: _pickCategory,
                            onClear: selectedCategory != null
                                ? () => setState(() => _categoryId = null)
                                : null,
                          ),
                        ],

                        const SizedBox(height: 16),

                        // 4. Clean Details Card (Date, Payment, Payee, Note, Labels)
                        const _SectionLabel(label: 'Details'),
                        const SizedBox(height: 6),
                        Card(
                          margin: EdgeInsets.zero,
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Date & Time row
                              InkWell(
                                onTap: _pickDateTime,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.calendar_today_outlined,
                                        size: 19,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              isToday
                                                  ? 'Today, ${DateFormat('HH:mm').format(_selectedDateTime)}'
                                                  : isYesterday
                                                      ? 'Yesterday, ${DateFormat('HH:mm').format(_selectedDateTime)}'
                                                      : DateFormat(
                                                          'EEE, d MMM y · HH:mm',
                                                        ).format(
                                                          _selectedDateTime,
                                                        ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13.5,
                                                fontFeatures: kTabularFigures,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _TinyDatePill(
                                        label: 'Today',
                                        selected: isToday,
                                        onTap: () => _setQuickDate(now),
                                      ),
                                      const SizedBox(width: AppSpacing.xs + 2),
                                      _TinyDatePill(
                                        label: 'Yesterday',
                                        selected: isYesterday,
                                        onTap: () => _setQuickDate(
                                          now.subtract(
                                            const Duration(days: 1),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(indent: 45),

                              // Payee
                              if (_mode != 'transfer') ...[
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 14),
                                  child: TextField(
                                    controller: _payeeController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: InputDecoration(
                                      hintText: _mode == 'income'
                                          ? 'From / Payer (optional)'
                                          : 'Payee / Merchant (optional)',
                                      prefixIcon: const Icon(
                                        Icons.storefront_outlined,
                                        size: 20,
                                      ),
                                      prefixIconConstraints:
                                          const BoxConstraints(minWidth: 32),
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        vertical: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                const Divider(indent: 45),
                              ],

                              // Note
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                child: TextField(
                                  controller: _noteController,
                                  maxLines: 2,
                                  minLines: 1,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  decoration: const InputDecoration(
                                    hintText: 'Add a note (optional)',
                                    prefixIcon: Icon(
                                      Icons.notes_outlined,
                                      size: 20,
                                    ),
                                    prefixIconConstraints:
                                        BoxConstraints(minWidth: 32),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding:
                                        EdgeInsets.symmetric(vertical: 13),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 5. Payment Method Chips
                        const _SectionLabel(label: 'Payment method'),
                        const SizedBox(height: AppSpacing.xs + 2),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final method in AppConstants.paymentTypes) ...[
                                ChoiceChip(
                                  label: Text(method),
                                  showCheckmark: false,
                                  selected: _paymentType == method,
                                  onSelected: (selected) {
                                    setState(() {
                                      _paymentType = selected ? method : null;
                                    });
                                  },
                                ),
                                const SizedBox(width: AppSpacing.sm),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: AppSpacing.lg),

                        // 6. Labels / Tags
                        const _SectionLabel(label: 'Labels'),
                        const SizedBox(height: AppSpacing.xs + 2),
                        TextField(
                          controller: _labelInputController,
                          onSubmitted: _addLabel,
                          decoration: InputDecoration(
                            hintText: 'Add label (e.g., trip, work)',
                            prefixIcon:
                                const Icon(Icons.tag_outlined, size: 18),
                            isDense: true,
                            suffixIcon: IconButton(
                              tooltip: 'Add label',
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 18,
                              ),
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
                                  visualDensity: VisualDensity.compact,
                                  onDeleted: () =>
                                      setState(() => _labels.remove(tag)),
                                ),
                            ],
                          ),
                        ],
                        if (suggestedLabels.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in suggestedLabels)
                                ActionChip(
                                  label: Text(
                                    '+ #$tag',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    setState(() => _labels.add(tag));
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
          ),

          // Sticky Footer Save Bar
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(
                top: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: accentColor,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: _saving || accounts.isEmpty ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_outlined, size: 18),
                      label: Text(
                        widget.existing == null
                            ? 'Save $modeLabel'
                            : 'Update $modeLabel',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeToggleBar extends StatelessWidget {
  const _ModeToggleBar({
    required this.selectedMode,
    required this.onChanged,
  });

  final String selectedMode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    final scheme = Theme.of(context).colorScheme;
    final modes = [
      (
        id: 'expense',
        label: 'Expense',
        icon: Icons.north_east_outlined,
        color: finance.expense,
      ),
      (
        id: 'income',
        label: 'Income',
        icon: Icons.south_west_outlined,
        color: finance.income,
      ),
      (
        id: 'transfer',
        label: 'Transfer',
        icon: Icons.swap_horiz_outlined,
        color: finance.transfer,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          for (final m in modes)
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  onTap: () => onChanged(m.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color:
                          selectedMode == m.id ? scheme.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: selectedMode == m.id
                          ? Border.all(color: m.color.withValues(alpha: 0.45))
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          m.icon,
                          size: 14,
                          color: selectedMode == m.id
                              ? m.color
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          m.label,
                          style: TextStyle(
                            fontWeight: selectedMode == m.id
                                ? FontWeight.w600
                                : FontWeight.w500,
                            fontSize: 12.5,
                            color: selectedMode == m.id
                                ? m.color
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _AccountChip extends StatelessWidget {
  const _AccountChip({
    required this.account,
    required this.selected,
    required this.onTap,
  });

  final Account account;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon =
        AppConstants.accountTypeIcons[account.type] ?? Icons.wallet_outlined;

    return Material(
      color: selected
          ? scheme.primaryContainer
          : (Theme.of(context).cardTheme.color ?? scheme.surface),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? scheme.onPrimaryContainer : scheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                account.name,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color:
                      selected ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                account.currency,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? scheme.onPrimaryContainer.withValues(alpha: 0.78)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransferAccountsCard extends StatelessWidget {
  const _TransferAccountsCard({
    required this.fromAccount,
    required this.toAccount,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
  });

  final Account? fromAccount;
  final Account? toAccount;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Column(
            children: [
              ListTile(
                onTap: onPickFrom,
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: finance.expenseContainer,
                  foregroundColor: finance.expense,
                  child: const Icon(Icons.north_east_outlined, size: 17),
                ),
                title: Text(
                  fromAccount?.name ?? 'Select source account',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  fromAccount != null
                      ? 'From · ${fromAccount!.currency}'
                      : 'From',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                contentPadding: const EdgeInsets.fromLTRB(14, 2, 60, 2),
              ),
              const Divider(indent: 62, endIndent: 56),
              ListTile(
                onTap: onPickTo,
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: finance.incomeContainer,
                  foregroundColor: finance.income,
                  child: const Icon(Icons.south_west_outlined, size: 17),
                ),
                title: Text(
                  toAccount?.name ?? 'Select destination account',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  toAccount != null ? 'To · ${toAccount!.currency}' : 'To',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                contentPadding: const EdgeInsets.fromLTRB(14, 2, 60, 2),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton.filledTonal(
              tooltip: 'Swap accounts',
              onPressed: onSwap,
              icon: const Icon(Icons.swap_vert_outlined, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectorTile extends StatelessWidget {
  const _SelectorTile({
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final Widget leading;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: leading,
        title: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
        trailing: const Icon(Icons.keyboard_arrow_down_outlined, size: 18),
      ),
    );
  }
}

class _CategorySelectorCard extends StatelessWidget {
  const _CategorySelectorCard({
    required this.category,
    required this.parentCategory,
    required this.onTap,
    required this.onClear,
  });

  final Category? category;
  final Category? parentCategory;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasCategory = category != null;
    final color = hasCategory
        ? AppConstants.parseColorHex(
            category!.color,
            fallback: AppConstants.parseColorHex(parentCategory?.color),
          )
        : scheme.onSurfaceVariant;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: Icon(
                      hasCategory
                          ? AppConstants.iconForKey(category!.icon)
                          : Icons.category_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (hasCategory)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.surface, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: hasCategory
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (parentCategory != null)
                            Text(
                              parentCategory!.name,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          Text(
                            category!.name,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ],
                      )
                    : Text(
                        'Select category',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Clear',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_outlined,
                    size: 17,
                    color: scheme.onSurfaceVariant,
                  ),
                  onPressed: onClear,
                ),
              Icon(
                Icons.chevron_right_outlined,
                size: 18,
                color: scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TinyDatePill extends StatelessWidget {
  const _TinyDatePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickNumpad extends StatelessWidget {
  const _QuickNumpad({
    required this.accentColor,
    required this.onKey,
  });

  final Color accentColor;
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
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (final row in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              child: Row(
                children: [
                  for (final key in row)
                    Expanded(
                      flex: row.length == 2 ? 2 : 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xxs,
                        ),
                        child: _buildKey(context, key, scheme),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKey(BuildContext context, String key, ColorScheme scheme) {
    final isEquals = key == '=';
    final isClear = key == 'C';
    final isOperator = const ['/', '*', '-', '+'].contains(key);

    final bg = isEquals
        ? accentColor
        : isClear
            ? scheme.surface
            : isOperator
                ? scheme.surfaceContainer
                : scheme.surface;
    final fg = isEquals
        ? Colors.white
        : isClear
            ? scheme.error
            : isOperator
                ? accentColor
                : scheme.onSurface;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: () => onKey(key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm + 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: isEquals ? null : Border.all(color: scheme.outlineVariant),
          ),
          child: Center(
            child: key == '⌫'
                ? Icon(Icons.backspace_outlined, size: 17, color: fg)
                : Text(
                    key,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: fg,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Minimal recursive-descent arithmetic parser supporting chained `+`, `-`,
/// `*`, `/` with standard precedence and unary leading `+`/`-`.
class _ArithmeticParser {
  _ArithmeticParser(this._input);

  final String _input;
  int _pos = 0;

  double? parse() {
    try {
      final result = _parseExpression();
      if (_pos != _input.length) return null;
      return result.isFinite ? result : null;
    } catch (_) {
      return null;
    }
  }

  double _parseExpression() {
    var value = _parseTerm();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '+' || ch == '-') {
        _pos++;
        final rhs = _parseTerm();
        value = ch == '+' ? value + rhs : value - rhs;
      } else {
        break;
      }
    }
    return value;
  }

  double _parseTerm() {
    var value = _parseFactor();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '*' || ch == '/') {
        _pos++;
        final rhs = _parseFactor();
        if (ch == '/' && rhs == 0) {
          throw StateError('Division by zero');
        }
        value = ch == '*' ? value * rhs : value / rhs;
      } else {
        break;
      }
    }
    return value;
  }

  double _parseFactor() {
    if (_pos < _input.length &&
        (_input[_pos] == '+' || _input[_pos] == '-')) {
      final sign = _input[_pos] == '-' ? -1.0 : 1.0;
      _pos++;
      return sign * _parseFactor();
    }
    final start = _pos;
    var hasDot = false;
    while (_pos < _input.length) {
      final code = _input.codeUnitAt(_pos);
      if (code >= 48 && code <= 57) {
        _pos++;
      } else if (code == 46 && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) {
      throw const FormatException('Expected number');
    }
    return double.parse(_input.substring(start, _pos));
  }
}
