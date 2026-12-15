import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/customer.dart';
import '../models/rental.dart';
import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/rental_widgets.dart';

/// Rental history (ADP-171) — opened from "History & receipts" on Rentals.
/// Every rental the shop has ever had (app customers + walk-ins), newest
/// first, grouped by day. Filters: All / Completed / Cancelled, and a day.
/// Loads 20 at a time ("Show more"); pull down to refresh.
/// Tapping a rental shows a short summary (full receipt: next task).
class RentalHistoryScreen extends StatefulWidget {
  const RentalHistoryScreen({super.key});

  @override
  State<RentalHistoryScreen> createState() => _RentalHistoryScreenState();
}

class _RentalHistoryScreenState extends State<RentalHistoryScreen> {
  // Chip labels and the matching filter for OwnerApi.fetchHistory.
  static const _filterLabels = ['All', 'Completed', 'Cancelled'];
  static const _filterValues = ['all', 'completed', 'cancelled'];

  int _filter = 0; // All
  DateTime? _day; // null = any day

  final List<RentalHistoryItem> _items = [];
  bool _loading = true; // first page
  bool _loadingMore = false; // "Show more"
  bool _hasMore = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  /// Loads the first page again (new filter, new day, or pull to refresh).
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await OwnerApi.fetchHistory(
          filter: _filterValues[_filter], day: _day);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _hasMore = page.length == OwnerApi.historyPageSize;
      });
    } catch (e) {
      debugPrint('History: could not load. $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Adds the next 20 rentals under the ones already shown.
  Future<void> _showMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await OwnerApi.fetchHistory(
          filter: _filterValues[_filter], day: _day, offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == OwnerApi.historyPageSize;
      });
    } catch (e) {
      debugPrint('History: could not load more. $e');
      if (mounted) {
        showTopNotice(context,
            title: "Couldn't load more rentals",
            lines: ['Check your internet connection and try again.'],
            type: NoticeType.error);
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(2025),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = picked);
    _reload();
  }

  void _clearDay() {
    setState(() => _day = null);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Rental history'),
      body: RefreshIndicator(
        color: AppColors.dark,
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // ---- Filters ----
            OptionChips(
              options: _filterLabels,
              selected: _filter,
              onChanged: (i) {
                setState(() => _filter = i);
                _reload();
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SmallButton(
                  label: _day == null ? 'Pick a date' : formatDate(_day!),
                  icon: Icons.calendar_today_outlined,
                  primary: false,
                  onPressed: _pickDay,
                ),
                if (_day != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _clearDay,
                    child: Text('Show all dates',
                        style: inter(13,
                            weight: FontWeight.w600, color: AppColors.text2)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            ..._body(),
          ],
        ),
      ),
    );
  }

  /// The list, or loading / error / empty text.
  List<Widget> _body() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child:
              Center(child: CircularProgressIndicator(color: AppColors.dark)),
        ),
      ];
    }
    if (_failed) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Column(
            children: [
              Text("Couldn't load rental history",
                  style: inter(15, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Check your internet connection.',
                  style: inter(13, color: AppColors.text2)),
              const SizedBox(height: 12),
              SmallButton(label: 'Try again', onPressed: _reload),
            ],
          ),
        ),
      ];
    }
    if (_items.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              _day == null
                  ? 'No rentals yet'
                  : 'No rentals on ${formatDate(_day!)}',
              style: inter(14, color: AppColors.hint),
            ),
          ),
        ),
      ];
    }

    // Newest first, with a heading for each day.
    final widgets = <Widget>[];
    String? lastDay;
    for (final item in _items) {
      final day = formatDate(item.rental.scheduledStart);
      if (day != lastDay) {
        if (lastDay != null) widgets.add(const SizedBox(height: 16));
        widgets.add(SectionTitle(_dayHeading(item.rental.scheduledStart)));
        lastDay = day;
      }
      widgets.add(_HistoryRow(item: item, onTap: () => _showSummary(item)));
    }
    if (_hasMore) {
      widgets
        ..add(const SizedBox(height: 16))
        ..add(Center(
          child: _loadingMore
              ? const CircularProgressIndicator(color: AppColors.dark)
              : SmallButton(
                  label: 'Show more', primary: false, onPressed: _showMore),
        ));
    }
    return widgets;
  }

  /// "Today", "Yesterday", or "14 Dec 2026".
  String _dayHeading(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return formatDate(d);
  }

  /// Short summary of one rental. The full receipt comes in the next task.
  void _showSummary(RentalHistoryItem item) {
    final r = item.rental;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(r.vehicleName,
                        style: inter(18, weight: FontWeight.w700)),
                  ),
                  RentalBadge(item.statusLabel,
                      filled: r.status == 'completed'),
                ],
              ),
              const SizedBox(height: 4),
              Text(r.customerName, style: inter(14, color: AppColors.text2)),
              const SizedBox(height: 14),
              _copyLine(sheet, 'Booking code', r.bookingCode),
              _copyLine(sheet, 'Rental ID', r.id),
              _line('Date', formatDate(r.scheduledStart)),
              _line('Booked',
                  '${formatClock(r.scheduledStart)} – ${formatClock(r.scheduledEnd)} · ${r.durationLabel}'),
              if (item.returnedAt != null)
                _line('Returned', formatClock(item.returnedAt!)),
              _line('Customer type', r.isWalkIn ? 'Walk-in' : 'App'),
              if (r.isWalkIn && r.walkInPhone != null)
                _line('Contact number', r.walkInPhone!),
              _line('Booking price', r.totalLabel),
              _line('Amount paid', formatRM(item.paidTotal), bold: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: inter(14, color: AppColors.text2)),
          ),
          Expanded(
            child: Text(value,
                style: inter(14,
                    weight: bold ? FontWeight.w700 : FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  /// A line with a Copy button, e.g. for the booking code.
  Widget _copyLine(BuildContext sheet, String label, String value) {
    return Row(
      children: [
        Expanded(child: _line(label, value)),
        IconButton(
          tooltip: 'Copy',
          icon: const Icon(Icons.copy, size: 18, color: AppColors.text2),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            showTopNotice(context,
                title: '$label copied', type: NoticeType.success);
          },
        ),
      ],
    );
  }
}

/// One rental in the history list: vehicle + customer, time and amount,
/// status badge on the right.
class _HistoryRow extends StatelessWidget {
  final RentalHistoryItem item;
  final VoidCallback onTap;

  const _HistoryRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = item.rental;
    return InkWell(
      onTap: onTap,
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
                  Text(r.title, style: inter(15, weight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                    '${formatClock(r.scheduledStart)} · ${r.bookingCode} · '
                    '${formatRM(item.paidTotal)} paid',
                    style: inter(13, color: AppColors.text2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RentalBadge(item.statusLabel, filled: r.status == 'completed'),
          ],
        ),
      ),
    );
  }
}
