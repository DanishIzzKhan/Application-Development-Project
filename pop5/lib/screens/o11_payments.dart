import '../widgets/auto_refresh.dart';
import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';
import 'package:flutter/material.dart';
import '../services/owner_api.dart';

class O11PaymentsScreen extends StatefulWidget {
  const O11PaymentsScreen({super.key});

  @override
  State<O11PaymentsScreen> createState() => _O11PaymentsScreenState();
}

class _O11PaymentsScreenState extends State<O11PaymentsScreen>
    with AutoRefresh<O11PaymentsScreen> {
  static const Color _dark = AppColors.ink;
  static const Color _muted = AppColors.text2;
  static const Color _border = AppColors.divider;

  OwnerPaymentsData? _data;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPayments();
    startAutoRefresh();
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  @override
  Future<void> silentRefresh() async {
    if (_submitting || _loading) return;
    await _loadPayments(silent: true);
  }

  Future<void> _loadPayments({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await OwnerApi.fetchPaymentsData();
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (silent) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  String _formatRm(double value) {
    final hasDecimals = (value * 100).round() % 100 != 0;
    final raw =
        hasDecimals ? value.toStringAsFixed(2) : value.round().toString();
    final parts = raw.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length > 1 ? 'RM $intPart.${parts[1]}' : 'RM $intPart';
  }

  Future<void> _openCollectDialog(FailedPaymentItem item) async {
    String selectedMethod = 'Cash';
    const methods = ['Cash', 'TnG', 'Bank QR', 'Card'];

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Collect RM ${item.amount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.title} · ${item.reason}',
                    style: const TextStyle(fontSize: 13, color: _muted),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Payment method',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: methods.map((m) {
                      final active = selectedMethod == m;
                      return ChoiceChip(
                        label: Text(m),
                        selected: active,
                        selectedColor: AppColors.teal,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: active ? Colors.white : _dark,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: _dark),
                        ),
                        onSelected: (_) =>
                            setSheetState(() => selectedMethod = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Mark as collected',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || _submitting) return;
    setState(() => _submitting = true);
    try {
      await OwnerApi.collectFailedPayment(
        paymentId: item.paymentId,
        method: selectedMethod,
      );
      if (!mounted) return;
      _showSnack(
          'Collected RM ${item.amount.toStringAsFixed(2)} via $selectedMethod');
      await _loadPayments();
    } catch (e) {
      if (!mounted) return;
      _showSnack(friendlyError(e, 'Failed to collect payment'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openConfirmPendingDialog(PendingPaymentItem item) async {
    const methods = ['Cash', 'TnG', 'Bank QR', 'Card'];
    String selectedMethod =
        methods.contains(item.preferredMethod) ? item.preferredMethod : 'Cash';

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Confirm payment',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.title} (${item.rentalId})',
                    style: const TextStyle(fontSize: 13, color: _muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Received via',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: methods.map((m) {
                      final active = selectedMethod == m;
                      return ChoiceChip(
                        label: Text(m),
                        selected: active,
                        selectedColor: AppColors.teal,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: active ? Colors.white : _dark,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: _dark),
                        ),
                        onSelected: (_) =>
                            setSheetState(() => selectedMethod = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Confirm payment',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || _submitting) return;
    setState(() => _submitting = true);
    try {
      await OwnerApi.confirmPendingPaymentItem(
        paymentId: item.paymentId,
        rentalId: item.rentalId,
        rentalStatus: item.rentalStatus,
        method: selectedMethod,
      );
      if (!mounted) return;
      _showSnack('Payment confirmed ($selectedMethod)');
      await _loadPayments();
    } catch (e) {
      if (!mounted) return;
      _showSnack(friendlyError(e, 'Failed to confirm payment'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openRecordCashSheet() async {
    final options = _data?.rentalOptions ?? [];
    if (options.isEmpty) {
      _showSnack('No rentals available to attach cash payment');
      return;
    }

    PaymentRentalOption selectedRental = options.first;
    String selectedType = selectedRental.rentalStatus == 'pending_payment'
        ? 'upfront'
        : 'late_charge';
    final amountController = TextEditingController(
      text: selectedRental.suggestedAmount > 0
          ? selectedRental.suggestedAmount.toStringAsFixed(2)
          : '',
    );

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 20 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Record cash payment',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Booking',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<PaymentRentalOption>(
                    initialValue: selectedRental,
                    isExpanded: true,
                    decoration: _inputDecoration('Select booking'),
                    items: options.map((opt) {
                      return DropdownMenuItem(
                        value: opt,
                        child: Text(
                          opt.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, color: _dark),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setSheetState(() {
                        selectedRental = val;
                        selectedType = val.rentalStatus == 'pending_payment'
                            ? 'upfront'
                            : 'late_charge';
                        amountController.text = val.suggestedAmount > 0
                            ? val.suggestedAmount.toStringAsFixed(2)
                            : '';
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Charge type',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      ('upfront', 'Upfront'),
                      ('extension', 'Extension'),
                      ('late_charge', 'Late charge'),
                    ].map((entry) {
                      final active = selectedType == entry.$1;
                      return ChoiceChip(
                        label: Text(entry.$2),
                        selected: active,
                        selectedColor: AppColors.teal,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: active ? Colors.white : _dark,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: _dark),
                        ),
                        onSelected: (_) =>
                            setSheetState(() => selectedType = entry.$1),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Amount (RM)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _dark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: amountController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 14, color: _dark),
                    decoration: _inputDecoration('e.g. 15.00'),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Save cash payment',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    final parsedAmount = double.tryParse(amountController.text.trim()) ?? 0.0;
    amountController.dispose();

    if (saved != true || _submitting) return;
    if (parsedAmount <= 0) {
      _showSnack('Please enter a valid amount');
      return;
    }

    setState(() => _submitting = true);
    try {
      await OwnerApi.recordCashPayment(
        rentalId: selectedRental.rentalId,
        rentalStatus: selectedRental.rentalStatus,
        amount: parsedAmount,
        paymentType: selectedType,
      );
      if (!mounted) return;
      _showSnack('Cash payment RM ${parsedAmount.toStringAsFixed(2)} recorded');
      await _loadPayments();
    } catch (e) {
      if (!mounted) return;
      _showSnack(friendlyError(e, 'Failed to record cash payment'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _dark),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: const Text(
          'Payments',
          style: TextStyle(
            color: _dark,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: _dark),
            tooltip: 'Refresh',
            onPressed: _loading ? null : _loadPayments,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.transparent),
        ),
      ),
      body: RefreshIndicator(
        color: _dark,
        onRefresh: _loadPayments,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: BikeLoading(),
                )
              : _error != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 80),
                      child: Center(
                        child: Column(
                          children: [
                            Text(
                              'Failed to load payments:\n$_error',
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(color: _muted, fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _loadPayments,
                              child: const Text(
                                'Retry',
                                style: TextStyle(color: _dark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _buildContent(),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final data = _data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top KPI Cards
        Row(
          children: [
            Expanded(
              child: _buildSummaryCard(_formatRm(data.todayRevenue), 'Today'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildSummaryCard(
                _formatRm(data.monthRevenue),
                'This month',
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Failed auto-charges
        const Text(
          'Failed auto-charges',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 8),
        if (data.failedCharges.isEmpty)
          _buildEmptyBox('No failed auto-charges.')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: data.failedCharges.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final item = data.failedCharges[index];
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _dark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.reason} · RM ${item.amount.toStringAsFixed(2)}',
                              style:
                                  const TextStyle(fontSize: 12, color: _muted),
                            ),
                          ],
                        ),
                      ),
                      _buildBadge('FAILED', filled: false),
                      const SizedBox(width: 8),
                      _buildSmallDarkButton(
                        'Collect',
                        onTap: () => _openCollectDialog(item),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 18),

        // Waiting for confirmation
        const Text(
          'Waiting for confirmation',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 8),
        if (data.waitingConfirmation.isEmpty)
          _buildEmptyBox('No payments waiting for confirmation.')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: data.waitingConfirmation.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final item = data.waitingConfirmation[index];
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _dark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.subtitle,
                              style:
                                  const TextStyle(fontSize: 12, color: _muted),
                            ),
                          ],
                        ),
                      ),
                      _buildSmallDarkButton(
                        'Open',
                        onTap: () => _openConfirmPendingDialog(item),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 18),

        // Recent payments
        const Text(
          'Recent payments',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 8),
        if (data.recentPayments.isEmpty)
          _buildEmptyBox('No completed payments recorded yet.')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: data.recentPayments.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final item = data.recentPayments[index];
                return _buildPaymentRow(
                  title: item.title,
                  subtitle: item.subtitle,
                  badge: item.isAuto ? 'AUTO' : 'PAID',
                  filledBadge: item.isAuto,
                );
              },
            ),
          ),
        const SizedBox(height: 16),

        // Record cash payment button
        SizedBox(
          width: double.infinity,
          height: 46,
          child: OutlinedButton.icon(
            onPressed: _submitting ? null : _openRecordCashSheet,
            icon: const Icon(Icons.add, color: _dark, size: 20),
            label: const Text(
              'Record cash payment',
              style: TextStyle(
                color: _dark,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: _dark, width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyBox(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: _muted),
      ),
    );
  }

  Widget _buildSummaryCard(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _dark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentRow({
    required String title,
    required String subtitle,
    required String badge,
    bool filledBadge = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _dark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
              ],
            ),
          ),
          _buildBadge(badge, filled: filledBadge),
        ],
      ),
    );
  }

  Widget _buildBadge(String label, {required bool filled}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? _dark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _dark, width: 1.2),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : _dark,
        ),
      ),
    );
  }

  Widget _buildSmallDarkButton(String label, {required VoidCallback onTap}) {
    return SizedBox(
      height: 34,
      child: ElevatedButton(
        onPressed: _submitting ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dark, width: 1.5),
      ),
    );
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }
}
