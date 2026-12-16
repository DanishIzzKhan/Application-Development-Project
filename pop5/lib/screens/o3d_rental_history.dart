import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../models/rental.dart';
import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/rental_widgets.dart';
import 'o3e_receipt.dart';

/// Rental history (ADP-171) — opened from "History & receipts" on Rentals.
/// Every rental the shop has ever had (app customers + walk-ins), newest
/// first, grouped by day. Filters: All / Completed / Cancelled, and a day.
/// Loads 20 at a time ("Show more"); pull down to refresh.
/// Tapping a rental opens its receipt (ReceiptScreen).
///
/// Search box (ADP-173): booking code, rental ID, HitPay reference, name or
/// phone. An exact code / ID / HitPay match opens the receipt straight away.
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

  // ---- Search (ADP-173) ----
  final _search = TextEditingController();
  String? _query; // null = not searching, show the normal list
  final List<RentalHistoryItem> _results = [];

  @override
  void initState() {
    super.initState();
    _reload();
    // Redraw while typing, so the clear (x) button shows.
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Searches the whole history for what was typed.
  Future<void> _runSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return _clearSearch();
    FocusScope.of(context).unfocus(); // hide the keyboard
    setState(() {
      _query = q;
      _loading = true;
      _failed = false;
      _results.clear();
    });
    try {
      final found = await OwnerApi.searchRentals(q);
      if (!mounted) return;
      setState(() => _results.addAll(found.items));
      // Booking code / rental ID / HitPay reference: open the receipt.
      if (found.exact && found.items.length == 1) {
        _openReceipt(found.items.first);
      }
    } catch (e) {
      debugPrint('History search failed: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Back to the normal list (filters + date).
  void _clearSearch() {
    _search.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _query = null;
      _results.clear();
      _failed = false;
    });
    if (_items.isEmpty) _reload();
  }

  /// Pull to refresh / Try again: repeats the search, or reloads the list.
  Future<void> _refresh() => _query != null ? _runSearch() : _reload();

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
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // ---- Search ----
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              style: inter(15),
              decoration: InputDecoration(
                hintText: 'Booking code, RNT-…, HitPay ref, name, phone',
                hintStyle: inter(14, color: AppColors.hint),
                prefixIcon: const Icon(Icons.search, color: AppColors.text2),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close, color: AppColors.text2),
                        onPressed: _clearSearch,
                      ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                enabledBorder: _border(AppColors.border),
                focusedBorder: _border(AppColors.ink),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: FilledButton(
                onPressed: _loading ? null : _runSearch,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.dark,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text('Search',
                    style: inter(15,
                        weight: FontWeight.w600, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 14),

            if (_query != null) ...[
              // ---- Search results ----
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _loading
                          ? 'Searching for "$_query"…'
                          : '${_results.length} result${_results.length == 1 ? '' : 's'} for "$_query"',
                      style: inter(14, weight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: _clearSearch,
                    child: Text('All rentals',
                        style: inter(13,
                            weight: FontWeight.w600, color: AppColors.text2)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ] else ...[
              // ---- Filters ----
              _FilterTabs(
                labels: _filterLabels,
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
            ],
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
              SmallButton(label: 'Try again', onPressed: _refresh),
            ],
          ),
        ),
      ];
    }
    final list = _query != null ? _results : _items;
    if (list.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              _query != null
                  ? 'No rental found for "$_query"'
                  : _day == null
                      ? 'No rentals yet'
                      : 'No rentals on ${formatDate(_day!)}',
              textAlign: TextAlign.center,
              style: inter(14, color: AppColors.hint),
            ),
          ),
        ),
      ];
    }

    // Newest first, with a heading for each day.
    final widgets = <Widget>[];
    String? lastDay;
    for (final item in list) {
      final day = formatDate(item.rental.scheduledStart);
      if (day != lastDay) {
        if (lastDay != null) widgets.add(const SizedBox(height: 16));
        widgets.add(SectionTitle(_dayHeading(item.rental.scheduledStart)));
        lastDay = day;
      }
      widgets.add(_HistoryRow(item: item, onTap: () => _openReceipt(item)));
    }
    if (_hasMore && _query == null) {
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

  /// Opens the full receipt of one rental.
  void _openReceipt(RentalHistoryItem item) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReceiptScreen(rentalId: item.rental.id),
    ));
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
}

/// All / Completed / Cancelled in one row, equal widths, like a tab switch.
class _FilterTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  const _FilterTabs({
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.dark, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6.5),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0)
                const VerticalDivider(
                    width: 1.5, thickness: 1.5, color: AppColors.dark),
              Expanded(
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: Container(
                    alignment: Alignment.center,
                    color: i == selected ? AppColors.dark : Colors.white,
                    child: Text(
                      labels[i],
                      style: inter(13,
                          weight: FontWeight.w600,
                          color: i == selected ? Colors.white : AppColors.dark),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

OutlineInputBorder _border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: 1.5),
    );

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
