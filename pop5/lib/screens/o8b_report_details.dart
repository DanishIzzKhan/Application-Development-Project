import 'package:flutter/material.dart';

import '../services/owner_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/rental_widgets.dart';
import 'o13_service_history.dart';

/// O8b Report details (ADP-230) — opened from a "problem reported" alert
/// in O8. Shows what the customer wrote in C11, the photo they took (tap
/// for full screen), and a shortcut to the vehicle's O13 Service history.
class ReportDetailsScreen extends StatefulWidget {
  final String rentalId;
  final DateTime? alertAt; // when the alert was made: finds the right report

  const ReportDetailsScreen({super.key, required this.rentalId, this.alertAt});

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen> {
  CustomerReportDetails? _report;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final r = await OwnerApi.fetchCustomerReport(
          rentalId: widget.rentalId, alertAt: widget.alertAt);
      if (!mounted) return;
      setState(() => _report = r);
    } catch (e) {
      debugPrint('Report details failed: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openPhoto(String url) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _FullPhoto(url: url),
    ));
  }

  void _openServiceHistory(CustomerReportDetails r) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => O13ServiceHistoryScreen(
        vehicleId: r.vehicleId,
        vehicleName: r.vehicleTitle,
        initialUnderRepair: false,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const AppHeader(title: 'Problem reported'),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: BikeLoading());
    if (_failed || _report == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  _failed
                      ? "Couldn't load the report"
                      : 'Report not found for rental ${widget.rentalId}',
                  textAlign: TextAlign.center,
                  style: inter(15, weight: FontWeight.w600)),
              const SizedBox(height: 12),
              if (_failed) SmallButton(label: 'Try again', onPressed: _load),
            ],
          ),
        ),
      );
    }

    final r = _report!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ---- Who / when ----
        Text(r.vehicleTitle, style: inter(20, weight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
          'Reported by ${r.reportedBy} · ${formatDateTime(r.reportedAt)}'
          ' · rental ${r.rentalId}',
          style: inter(13, color: AppColors.text2),
        ),
        if (r.resolved) ...[
          const SizedBox(height: 8),
          Text('Already fixed: a service was logged after this report.',
              style: inter(13, weight: FontWeight.w600, color: AppColors.teal)),
        ],
        const SizedBox(height: 16),

        // ---- What the customer wrote ----
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            r.description.isEmpty ? 'No details given.' : r.description,
            style: inter(15),
          ),
        ),
        const SizedBox(height: 16),

        // ---- Photo ----
        Text('Photo', style: inter(15, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (r.photoUrl != null)
          GestureDetector(
            onTap: () => _openPhoto(r.photoUrl!),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(
                r.photoUrl!,
                height: 260,
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (c, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 260,
                        child: Center(child: CircularProgressIndicator())),
                errorBuilder: (c, e, s) => _noPhoto("Couldn't load the photo"),
              ),
            ),
          )
        else
          _noPhoto(r.hasPhoto
              ? "Couldn't load the photo"
              : 'The customer did not attach a photo.'),
        if (r.photoUrl != null) ...[
          const SizedBox(height: 6),
          Text('Tap the photo to see it full screen.',
              style: inter(12, color: AppColors.hint)),
        ],
        const SizedBox(height: 24),

        // ---- Next step: O13 ----
        PrimaryButton(
          label: 'Open service history',
          onPressed: () => _openServiceHistory(r),
        ),
      ],
    );
  }

  Widget _noPhoto(String text) {
    return Container(
      height: 90,
      width: double.infinity,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(text, style: inter(13, color: AppColors.hint)),
    );
  }
}

/// Full-screen photo; pinch to zoom.
class _FullPhoto extends StatelessWidget {
  final String url;
  const _FullPhoto({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
