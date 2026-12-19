import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/customer.dart' show formatDate;
import '../services/owner_customers_api.dart';
import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import '../widgets/rental_widgets.dart';
import 'o3e_receipt.dart';

/// O17b Customer account (owner): profile, IC, saved card, rentals, payments
/// and receipts, plus "Delete customer".
/// Pops true when the customer was deleted, so the list refreshes.
class O17bCustomerAccount extends StatefulWidget {
  final String customerId;
  const O17bCustomerAccount({super.key, required this.customerId});

  @override
  State<O17bCustomerAccount> createState() => _O17bCustomerAccountState();
}

class _O17bCustomerAccountState extends State<O17bCustomerAccount> {
  CustomerAccount? _a;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final a = await OwnerCustomersApi.fetchAccount(widget.customerId);
      if (mounted) setState(() => _a = a);
    } catch (e) {
      if (mounted) {
        setState(() => _error = friendlyError(e, "Couldn't load this customer"));
      }
    }
  }

  String _rm(double v) => 'RM ${v.toStringAsFixed(2)}';

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    showTopNotice(context, title: '$what copied', type: NoticeType.success);
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: const AppHeader(title: 'Customer'),
        body: _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: inter(14, color: AppColors.text2)),
                    const SizedBox(height: 12),
                    SmallButton(label: 'Try again', onPressed: _load),
                  ],
                ),
              )
            : const BikeLoading(),
      );
    }

    final c = a.info;
    final lateDue = a.unpaidLate;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const AppHeader(title: 'Customer'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // ----- Profile -----
          OutlinedCard(
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      color: AppColors.tealSoft, shape: BoxShape.circle),
                  child: Text(
                      c.title.isEmpty ? '?' : c.title[0].toUpperCase(),
                      style: inter(22,
                          weight: FontWeight.w800, color: AppColors.teal)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.title, style: inter(17, weight: FontWeight.w800)),
                      Text('@${c.username}',
                          style: inter(13, color: AppColors.text2)),
                      if (c.since != null)
                        Text('Customer since ${formatDate(c.since!)}',
                            style: inter(12, color: AppColors.hint)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (lateDue > 0) ...[
            OutlinedCard(
              color: AppColors.amberSoft,
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        'Unpaid late charge: ${_rm(lateDue)}. This customer '
                        'cannot book until it is paid.',
                        style: inter(13, weight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // ----- Contact -----
          OutlinedCard(
            child: Column(
              children: [
                _infoRow('Phone', c.phone, onCopy: () => _copy(c.phone!, 'Phone')),
                const Divider(color: AppColors.divider, height: 22),
                _infoRow('Email', c.email, onCopy: () => _copy(c.email!, 'Email')),
                const Divider(color: AppColors.divider, height: 22),
                _infoRow('Saved card', a.cardLabel ?? 'None'),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ----- IC -----
          OutlinedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.shield_outlined,
                        color: AppColors.ink, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          a.hasIc ? 'IC on file' : 'No IC on file',
                          style: inter(15, weight: FontWeight.w600)),
                    ),
                    if (a.hasIc)
                      SmallButton(
                        label: 'View IC',
                        primary: false,
                        onPressed: () => showIcViewer(context, c.title,
                            load: () => OwnerCustomersApi.openIc(a)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                    'Every view is recorded. Open only when needed, e.g. if a '
                    'vehicle is lost, stolen or damaged.',
                    style: inter(12, color: AppColors.hint)),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ----- Summary -----
          Row(
            children: [
              Expanded(child: _stat('${a.rentals.length}', 'Rentals')),
              const SizedBox(width: 10),
              Expanded(child: _stat(_rm(a.totalPaid), 'Total paid')),
            ],
          ),
          const SizedBox(height: 18),

          // ----- Rentals -----
          const SectionTitle('Rentals'),
          const SizedBox(height: 6),
          if (a.rentals.isEmpty)
            Text('No rentals yet.', style: inter(13, color: AppColors.text2))
          else
            for (final r in a.rentals) _rentalRow(r),
          const SizedBox(height: 18),

          // ----- Payments -----
          const SectionTitle('Payments and receipts'),
          const SizedBox(height: 6),
          if (a.payments.isEmpty)
            Text('No payments yet.', style: inter(13, color: AppColors.text2))
          else
            for (final p in a.payments) _paymentRow(p),
          const SizedBox(height: 28),

          // ----- Danger zone -----
          const SectionTitle('Delete customer'),
          const SizedBox(height: 6),
          Text(
              'Remove this customer\'s account. You can keep your rental and '
              'payment records, or erase everything.',
              style: inter(12.5, color: AppColors.text2)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => _confirmDelete(a),
              icon: const Icon(Icons.delete_outline, color: AppColors.red),
              label: Text('Delete customer',
                  style: inter(14.5,
                      weight: FontWeight.w700, color: AppColors.red)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.red, width: 1.4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Pieces ----------

  Widget _infoRow(String label, String? value, {VoidCallback? onCopy}) {
    final has = value != null && value.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(has ? value! : '-',
                  style: inter(14.5, weight: FontWeight.w600)),
              Text(label, style: inter(12, color: AppColors.text2)),
            ],
          ),
        ),
        if (has && onCopy != null)
          IconButton(
            icon: const Icon(Icons.copy_rounded,
                size: 18, color: AppColors.text2),
            onPressed: onCopy,
          ),
      ],
    );
  }

  Widget _stat(String value, String label) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: inter(18, weight: FontWeight.w800)),
          Text(label, style: inter(12, color: AppColors.text2)),
        ],
      ),
    );
  }

  Widget _rentalRow(CustomerRentalRow r) {
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ReceiptScreen(rentalId: r.id))),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border:
              Border(bottom: BorderSide(color: AppColors.divider, width: 1.5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.vehicle, style: inter(14.5, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                      '${formatDate(r.start)} · ${r.bookingCode} · ${_rm(r.total)}',
                      style: inter(12.5, color: AppColors.text2)),
                ],
              ),
            ),
            RentalBadge(_statusLabel(r.status), filled: false),
          ],
        ),
      ),
    );
  }

  String _statusLabel(String s) => switch (s) {
        'pending_payment' => 'Pending',
        'ready' => 'Ready',
        'checked_in' || 'active' => 'Active',
        'completed' => 'Completed',
        'cancelled' || 'expired' => 'Cancelled',
        _ => s,
      };

  Widget _paymentRow(CustomerPaymentRow p) {
    final when = p.when == null ? '' : formatDate(p.when!);
    final parts = [
      p.typeLabel,
      if (p.method != null && p.method!.isNotEmpty) p.method!,
      if (when.isNotEmpty) when,
      if (p.receiptNo != null && p.receiptNo!.isNotEmpty) p.receiptNo!,
    ];
    final paid = p.status == 'completed';
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ReceiptScreen(rentalId: p.rentalId))),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border:
              Border(bottom: BorderSide(color: AppColors.divider, width: 1.5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_rm(p.amount),
                      style: inter(14.5, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(parts.join(' · '),
                      style: inter(12.5, color: AppColors.text2)),
                ],
              ),
            ),
            RentalBadge(paid ? 'PAID' : p.status.toUpperCase(), filled: false),
          ],
        ),
      ),
    );
  }

  // ---------- Delete ----------

  Future<void> _confirmDelete(CustomerAccount a) async {
    final mode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Delete ${a.info.title}?',
                  style: inter(18, weight: FontWeight.w800)),
              const SizedBox(height: 14),
              _choice(
                ctx,
                icon: Icons.person_off_outlined,
                title: 'Delete personal data',
                text: 'Erases name, email, phone, IC photos, saved card and '
                    'notifications, and blocks the login. Rentals and payments '
                    'stay as "Deleted customer", so your records and totals '
                    'are unchanged. Recommended.',
                value: 'anonymize',
              ),
              const SizedBox(height: 10),
              _choice(
                ctx,
                icon: Icons.delete_forever_outlined,
                title: 'Delete everything',
                text: 'Also erases all rentals, payments and receipts of this '
                    'customer. Your totals will change. Cannot be undone.',
                value: 'delete',
                danger: true,
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Cancel',
                      style: inter(14, color: AppColors.text2)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mode == null || !mounted) return;

    // Type the username to confirm.
    final ok = await _typeToConfirm(a, mode);
    if (ok != true || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
          child: CircularProgressIndicator(color: AppColors.dark)),
    );
    try {
      await OwnerCustomersApi.deleteCustomer(a.info.id, mode);
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      showTopNotice(context,
          title: mode == 'delete'
              ? 'Customer deleted'
              : 'Customer data erased',
          type: NoticeType.success);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      showTopNotice(context,
          title: "Couldn't delete",
          lines: [e is String ? e : friendlyError(e)],
          type: NoticeType.error);
    }
  }

  Widget _choice(BuildContext ctx,
      {required IconData icon,
      required String title,
      required String text,
      required String value,
      bool danger = false}) {
    final color = danger ? AppColors.red : AppColors.ink;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.of(ctx).pop(value),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: danger ? AppColors.red : AppColors.divider, width: 1.4),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: inter(15, weight: FontWeight.w700, color: color)),
                  const SizedBox(height: 4),
                  Text(text, style: inter(12.5, color: AppColors.text2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _typeToConfirm(CustomerAccount a, String mode) {
    final controller = TextEditingController();
    final word = a.info.username;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
              mode == 'delete' ? 'Delete everything?' : 'Delete personal data?',
              style: inter(18, weight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Type  $word  to confirm. This cannot be undone.',
                  style: inter(13.5, color: AppColors.text2)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                onChanged: (_) => setLocal(() {}),
                style: inter(15),
                decoration: InputDecoration(
                  hintText: word,
                  hintStyle: inter(15, color: AppColors.hint),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: inter(14, color: AppColors.text2)),
            ),
            TextButton(
              onPressed: controller.text.trim() == word
                  ? () => Navigator.of(ctx).pop(true)
                  : null,
              child: Text('Delete',
                  style: inter(14, weight: FontWeight.w700, color: AppColors.red)),
            ),
          ],
        ),
      ),
    );
  }
}
