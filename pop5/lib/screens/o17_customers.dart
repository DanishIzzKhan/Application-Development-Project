import 'dart:async';

import 'package:flutter/material.dart';

import '../services/owner_customers_api.dart';
import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/common.dart';
import '../widgets/friendly_error.dart';
import '../widgets/rental_widgets.dart';
import 'o17b_customer_account.dart';

/// O17 Customers (owner): search every customer account and open one to see
/// their details, IC, rentals and receipts, or to delete the account.
class O17CustomersScreen extends StatefulWidget {
  const O17CustomersScreen({super.key});

  @override
  State<O17CustomersScreen> createState() => _O17CustomersScreenState();
}

class _O17CustomersScreenState extends State<O17CustomersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<CustomerListItem> _items = const [];
  bool _loading = true;
  String? _error;
  int _request = 0; // ignores answers that arrive after a newer search

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _load() async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await OwnerCustomersApi.search(_search.text);
      if (!mounted || id != _request) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() {
        _error = friendlyError(e, "Couldn't load customers");
        _loading = false;
      });
    }
  }

  Future<void> _open(CustomerListItem c) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => O17bCustomerAccount(customerId: c.id)),
    );
    if (deleted == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const AppHeader(title: 'Customers'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              style: inter(15),
              decoration: InputDecoration(
                hintText: 'Search name, username, phone or email',
                hintStyle: inter(14, color: AppColors.hint),
                prefixIcon:
                    const Icon(Icons.search, color: AppColors.text2, size: 22),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close,
                            color: AppColors.text2, size: 20),
                        onPressed: () {
                          _search.clear();
                          _load();
                          setState(() {});
                        },
                      ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide:
                      const BorderSide(color: AppColors.teal, width: 1.8),
                ),
              ),
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading && _items.isEmpty) return const BikeLoading();
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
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
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(
        child: Text(
          _search.text.trim().isEmpty
              ? 'No customers yet'
              : 'No customer matches "${_search.text.trim()}"',
          style: inter(14, color: AppColors.text2),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _row(_items[i]),
    );
  }

  Widget _row(CustomerListItem c) {
    final initial = c.title.isEmpty ? '?' : c.title[0].toUpperCase();
    final sub = [
      if (c.phone != null && c.phone!.isNotEmpty) c.phone!,
      if (c.email != null && c.email!.isNotEmpty) c.email!,
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _open(c),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: AppColors.softShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                  color: AppColors.tealSoft, shape: BoxShape.circle),
              child: Text(initial,
                  style: inter(18,
                      weight: FontWeight.w800, color: AppColors.teal)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('@${c.username}',
                      style: inter(12.5, color: AppColors.text2)),
                  if (sub.isNotEmpty)
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(12, color: AppColors.hint)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.text2),
          ],
        ),
      ),
    );
  }
}
