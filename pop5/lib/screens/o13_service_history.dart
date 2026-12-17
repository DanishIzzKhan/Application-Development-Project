import '../theme.dart';
import '../widgets/bike_loader.dart';
import '../widgets/friendly_error.dart';
import 'package:flutter/material.dart';
import '../services/owner_api.dart';

class O13ServiceHistoryScreen extends StatefulWidget {
  final String? vehicleId;
  final String vehicleName;
  final bool initialUnderRepair;

  const O13ServiceHistoryScreen({
    super.key,
    this.vehicleId,
    this.vehicleName = 'Bicycle B03',
    this.initialUnderRepair = true,
  });

  @override
  State<O13ServiceHistoryScreen> createState() =>
      _O13ServiceHistoryScreenState();
}

class _O13ServiceHistoryScreenState extends State<O13ServiceHistoryScreen> {
  static const Color _dark = AppColors.ink;
  static const Color _muted = AppColors.text2;
  static const Color _border = AppColors.divider;

  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late bool _underRepair;
  String? _resolvedVehicleId;
  late String _displayTitle;

  final _workController = TextEditingController();
  final _dateController = TextEditingController();
  DateTime _selectedServiceDate = DateTime.now();

  List<CustomerReportItem> _customerReports = [];
  List<ServiceLogItem> _history = [];

  bool _loading = true;
  bool _togglingStatus = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _underRepair = widget.initialUnderRepair;
    _resolvedVehicleId = widget.vehicleId;
    _displayTitle = widget.vehicleName;
    _dateController.text = _formatDate(_selectedServiceDate);
    _loadServiceData();
  }

  @override
  void dispose() {
    _workController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    return '$day ${_shortMonths[dt.month - 1]} ${dt.year}';
  }

  DateTime _parseServiceDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return _selectedServiceDate;

    final parts = text.split(RegExp(r'\s+'));
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final monthIdx = _shortMonths.indexWhere(
        (m) => m.toLowerCase() == parts[1].toLowerCase(),
      );
      final year = int.tryParse(parts[2]);
      if (day != null && monthIdx >= 0 && year != null) {
        return DateTime(year, monthIdx + 1, day);
      }
    }

    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;
    return _selectedServiceDate;
  }

  Future<void> _loadServiceData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await OwnerApi.fetchVehicleServiceData(
        vehicleId: _resolvedVehicleId,
        vehicleName: _displayTitle,
        fallbackUnderRepair: _underRepair,
      );
      if (!mounted) return;
      setState(() {
        _resolvedVehicleId = data.vehicleId;
        _displayTitle = data.vehicleTitle;
        _underRepair = data.isUnderRepair;
        _customerReports = data.customerReports;
        _history = data.serviceHistory;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _onToggleUnderRepair(bool nextValue) async {
    final vId = _resolvedVehicleId;
    if (vId == null || vId.isEmpty) {
      setState(() => _underRepair = nextValue);
      return;
    }
    if (_togglingStatus) return;

    final prevValue = _underRepair;
    setState(() {
      _underRepair = nextValue;
      _togglingStatus = true;
    });

    try {
      await OwnerApi.setVehicleUnderRepair(vId, nextValue);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextValue
                ? '$_displayTitle marked as under repair'
                : '$_displayTitle marked as available',
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _underRepair = prevValue);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, 'Failed to update status'))),
      );
    } finally {
      if (mounted) {
        setState(() => _togglingStatus = false);
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedServiceDate,
      firstDate: DateTime(now.year - 2),
      lastDate: now.add(const Duration(days: 30)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _dark,
            ),
          ),
          child: child!,
        );
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _selectedServiceDate = picked;
      _dateController.text = _formatDate(picked);
    });
  }

  Future<void> _saveRecord() async {
    final work = _workController.text.trim();
    if (work.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter work done')),
      );
      return;
    }

    final vId = _resolvedVehicleId;
    if (vId == null || vId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vehicle record not found in database')),
      );
      return;
    }

    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    try {
      final parsedDate = _parseServiceDate(_dateController.text);
      final saved = await OwnerApi.addMaintenanceRecord(
        vehicleId: vId,
        workDone: work,
        serviceDate: parsedDate,
      );
      if (!mounted) return;
      setState(() {
        _history.insert(0, saved);
        _workController.clear();
        _selectedServiceDate = DateTime.now();
        _dateController.text = _formatDate(_selectedServiceDate);
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maintenance record saved'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, 'Failed to save record'))),
      );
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
        title: Text(
          _displayTitle,
          style: const TextStyle(
            color: _dark,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.transparent),
        ),
      ),
      body: RefreshIndicator(
        color: _dark,
        onRefresh: _loadServiceData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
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
                              'Failed to load service history:\n$_error',
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(color: _muted, fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _loadServiceData,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Under repair toggle row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Under repair (cannot be booked)',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _dark,
                ),
              ),
            ),
            Switch(
              value: _underRepair,
              activeThumbColor: Colors.white,
              activeTrackColor: AppColors.teal,
              onChanged: _togglingStatus ? null : _onToggleUnderRepair,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Reported by customers
        const Text(
          'Reported by customers',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 8),
        if (_customerReports.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: const Text(
              'No customer issues reported for this vehicle.',
              style: TextStyle(fontSize: 12.5, color: _muted),
            ),
          )
        else
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _customerReports.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final report = _customerReports[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _dark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        report.subtitle,
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 20),

        // Record maintenance form
        const Text(
          'Record maintenance',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Work done',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _workController,
          style: const TextStyle(fontSize: 14, color: _dark),
          decoration: _inputDecoration('e.g. Adjusted brakes, replaced chain'),
        ),
        const SizedBox(height: 14),
        const Text(
          'Date',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _dateController,
          readOnly: true,
          onTap: _pickDate,
          style: const TextStyle(fontSize: 14, color: _dark),
          decoration: _inputDecoration('Select date').copyWith(
            suffixIcon: IconButton(
              icon: const Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: _muted,
              ),
              onPressed: _pickDate,
            ),
          ),
        ),
        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: _saving ? null : _saveRecord,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              _saving ? 'Saving...' : 'Save record',
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 22),

        // Service history list
        const Text(
          'Service history',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 8),
        if (_history.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppColors.softShadow,
            ),
            child: const Text(
              'No maintenance records logged yet.',
              style: TextStyle(fontSize: 12.5, color: _muted),
            ),
          )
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
              itemCount: _history.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final item = _history[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.workDone,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _dark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.dateLabel,
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
}
