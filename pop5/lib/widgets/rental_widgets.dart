import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/rental.dart';
import '../theme.dart';
import 'motion.dart';

/// Red for reminders and errors. Same red as the error border in
/// common.dart (AppField). Could move into AppColors if the group agrees.
final errorRed = AppColors.red;

/// Small rounded label. Filled = PAID, OVERDUE, CURRENT, AVAILABLE.
/// Outline = PENDING, LATE, ISSUE.
class RentalBadge extends StatelessWidget {
  final String text;
  final bool filled;

  const RentalBadge(this.text, {super.key, this.filled = true});

  @override
  Widget build(BuildContext context) {
    final t = text.toUpperCase();
    // Colour follows the meaning of the label.
    final Color tint;
    final Color soft;
    if (t.contains('OVERDUE') ||
        t.contains('LATE') ||
        t.contains('ISSUE') ||
        t.contains('FAIL') ||
        t.contains('REPAIR') ||
        t.contains('CANCEL')) {
      tint = AppColors.red;
      soft = AppColors.redSoft;
    } else if (t.contains('PENDING') ||
        t.contains('WAIT') ||
        t.contains('MAINT')) {
      tint = AppColors.amber;
      soft = AppColors.amberSoft;
    } else if (t.contains('RENT') ||
        t.contains('ACTIVE') ||
        t.contains('USE')) {
      tint = AppColors.orange;
      soft = AppColors.orangeSoft;
    } else if (t.contains('PAID') ||
        t.contains('AVAILABLE') ||
        t.contains('READY') ||
        t.contains('DONE') ||
        t.contains('COMPLETE')) {
      tint = AppColors.green;
      soft = AppColors.greenSoft;
    } else {
      tint = AppColors.teal;
      soft = AppColors.tealSoft;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? tint : soft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: inter(11,
            weight: FontWeight.w800, color: filled ? Colors.white : tint),
      ),
    );
  }
}

/// Bold section heading, e.g. "Waiting for payment".
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(text, style: inter(15, weight: FontWeight.w700));
  }
}

/// White card, 1.5 grey border, radius 10, padding 12.
/// Use [strong] for the dark 2px border (payment card on O5).
/// Set [error] to show a red 2px border (something still needs doing).
class OutlinedCard extends StatelessWidget {
  final Widget child;
  final bool strong;
  final bool error;
  final Color color;

  const OutlinedCard({
    super.key,
    required this.child,
    this.strong = false,
    this.error = false,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: (strong || error)
            ? Border.all(color: error ? errorRed : AppColors.teal, width: 2)
            : null,
        boxShadow: AppColors.softShadow,
      ),
      child: child,
    );
  }
}

/// Small button used inside rows ("Open", "Start", "End", "View IC").
/// [primary] = dark fill + white text, otherwise white with dark border.
class SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;

  const SmallButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const padding = EdgeInsets.symmetric(horizontal: 14);
    final text = Text(label,
        style: inter(13,
            weight: FontWeight.w600,
            color: primary ? Colors.white : AppColors.dark));
    final child = icon == null
        ? text
        : Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon,
                size: 16, color: primary ? Colors.white : AppColors.dark),
            const SizedBox(width: 6),
            text,
          ]);

    return SizedBox(
      height: 38,
      child: primary
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.dark,
                  padding: padding,
                  shape: shape),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                  padding: padding,
                  shape: shape,
                  side: const BorderSide(color: AppColors.teal, width: 1.5)),
              child: child,
            ),
    );
  }
}

/// Card at the top of O5 / O6 / O6c:
/// "Scooter S01 · ahmad_rides" / "Booking 3F9A1C2B · now · 1 hr 0 min" / optional link.
class RentalSummaryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? linkText;
  final VoidCallback? onLinkTap;

  const RentalSummaryCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.linkText,
    this.onLinkTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: inter(16, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(subtitle, style: inter(13, color: AppColors.text2)),
          if (linkText != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onLinkTap,
              child: Text(linkText!,
                  style:
                      inter(13, weight: FontWeight.w600, color: AppColors.ink)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the customer's IC (security record) after a confirmation.
/// Used by O5 and O3c. Every view must be recorded.
/// [front] / [back] = photos already in the app (sample walk-ins from O4).
/// [load] = real bookings: called only after the owner confirms. It records
/// the view in ic_access_log and downloads the photos from the private
/// bucket. If it fails, no photo is shown.
/// Full-screen view of one IC photo: pinch to zoom, drag to move.
void _showIcFullScreen(BuildContext context, String label, Uint8List photo) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 6,
              child: Center(child: Image.memory(photo, fit: BoxFit.contain)),
            ),
          ),
          Positioned(
            top: MediaQuery.of(ctx).padding.top + 8,
            left: 16,
            right: 16,
            child: Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: inter(15,
                          weight: FontWeight.w700, color: Colors.white)),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> showIcViewer(BuildContext context, String customer,
    {Uint8List? front,
    Uint8List? back,
    Future<({Uint8List? front, Uint8List? back})> Function()? load}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('View IC?', style: inter(18, weight: FontWeight.w700)),
      content: Text(
        'Open only when needed, e.g. if a vehicle is lost, stolen or '
        'damaged. This view will be recorded.',
        style: inter(14, color: AppColors.text2),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancel', style: inter(14, color: AppColors.text2)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text('View IC', style: inter(14, weight: FontWeight.w700)),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  if (load != null) {
    try {
      final photos = await load();
      front = photos.front;
      back = photos.back;
    } catch (e) {
      debugPrint('IC view failed: $e');
      if (context.mounted) {
        showTopNotice(context,
            title: "Couldn't open the IC",
            lines: ['Check your internet connection and try again.'],
            type: NoticeType.error);
      }
      return;
    }
    if (!context.mounted) return;
  }
  showTopNotice(context, title: 'IC view recorded', type: NoticeType.success);

  // One side of the IC: the real photo, or a sample box.
  Widget side(String label, Uint8List? photo) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: inter(13, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          photo != null
              ? GestureDetector(
                  onTap: () => _showIcFullScreen(context, label, photo),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(photo, fit: BoxFit.contain),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.zoom_out_map_rounded,
                              size: 16, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                )
              : Container(
                  height: 110,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                      load != null ? 'No $label photo' : '$label (sample)',
                      style: inter(12, color: AppColors.hint)),
                ),
        ],
      );

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('IC · $customer', style: inter(18, weight: FontWeight.w700)),
      // Front above back, so each photo can be shown large enough to read.
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            side('Front', front),
            const SizedBox(height: 12),
            side('Back', back),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Close', style: inter(14, weight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

/// One line of a [ChargesTable]: label on the left, amount on the right,
/// optional small note under the amount (e.g. "paid", "auto-charged").
class ChargeRow {
  final String label;
  final String amount;
  final String? note;
  const ChargeRow(this.label, this.amount, {this.note});
}

/// Rows of label + amount with a bold total underneath (O6, O6b, O6c).
class ChargesTable extends StatelessWidget {
  final List<ChargeRow> rows;
  final String totalLabel;
  final String total;

  const ChargesTable({
    super.key,
    required this.rows,
    required this.total,
    this.totalLabel = 'Total',
  });

  @override
  Widget build(BuildContext context) {
    Widget line(String label, String amount, String? note,
        {bool bold = false}) {
      final w = bold ? FontWeight.w700 : FontWeight.w400;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: inter(14, weight: w))),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(amount,
                    style: inter(14, weight: bold ? w : FontWeight.w600)),
                if (note != null)
                  Text(note, style: inter(12, color: AppColors.text2)),
              ],
            ),
          ],
        ),
      );
    }

    return OutlinedCard(
      child: Column(
        children: [
          for (final r in rows) line(r.label, r.amount, r.note),
          const Divider(color: AppColors.divider, thickness: 1.5, height: 16),
          line(totalLabel, total, null, bold: true),
        ],
      ),
    );
  }
}

/// Good / Minor issue / Damaged — compact pills in one row, one selected (O5, O6).
class ConditionChips extends StatelessWidget {
  final VehicleCondition value;
  final ValueChanged<VehicleCondition> onChanged;

  const ConditionChips({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final c in VehicleCondition.values) ...[
          if (c != VehicleCondition.values.first) const SizedBox(width: 8),
          _Chip(
            label: c.label,
            selected: c == value,
            onTap: () => onChanged(c),
          ),
        ],
      ],
    );
  }
}

/// Same compact pills as ConditionChips, for any list of choices
/// (e.g. O4 "Payment received": Cash / Touch 'n Go / Bank QR).
class OptionChips extends StatelessWidget {
  final List<String> options;
  final int selected; // index of the chosen option
  final ValueChanged<int> onChanged;

  const OptionChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < options.length; i++)
          _Chip(
            label: options[i],
            selected: i == selected,
            onTap: () => onChanged(i),
          ),
      ],
    );
  }
}

/// − / "1 hr 0 min" / +  with a hint underneath.
/// Each tap adds or removes [step] minutes (20-minute blocks).
class DurationStepper extends StatelessWidget {
  final int minutes;
  final ValueChanged<int> onChanged;
  final int step;
  final int min;
  final int max;
  final String hint;

  const DurationStepper({
    super.key,
    required this.minutes,
    required this.onChanged,
    this.step = 20,
    this.min = 20,
    this.max = 480,
    this.hint = 'Each tap adds or removes 20 minutes',
  });

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, VoidCallback? onTap) => SizedBox(
          width: 48,
          height: 48,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              side: BorderSide(
                  color: onTap == null ? AppColors.divider : AppColors.dark,
                  width: 1.5),
            ),
            child: Icon(icon,
                color: onTap == null ? AppColors.divider : AppColors.dark),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            button(Icons.remove,
                minutes > min ? () => onChanged(minutes - step) : null),
            Expanded(
              child: Text(formatDuration(minutes),
                  textAlign: TextAlign.center,
                  style: inter(18, weight: FontWeight.w700)),
            ),
            button(Icons.add,
                minutes < max ? () => onChanged(minutes + step) : null),
          ],
        ),
        const SizedBox(height: 6),
        Text(hint,
            textAlign: TextAlign.center,
            style: inter(12, color: AppColors.hint)),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.94,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.teal : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: selected ? AppColors.teal : AppColors.divider, width: 1.5),
        ),
        child: Text(label,
            style: inter(13,
                weight: FontWeight.w700,
                color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Top notification: slides in at the top of the screen, then disappears.
// ---------------------------------------------------------------------------

/// success = something worked (dark ✓), info = for your information (grey ⓘ),
/// error = something is missing or failed (red ⚠).
enum NoticeType { success, info, error }

OverlayEntry? _currentNotice;

/// Shows a notification at the top for about 3 seconds, then it slides away.
/// Tap it to close it early. Use this for every short message on owner screens.
///
///   showTopNotice(context, title: 'Payment recorded', type: NoticeType.success);
///   showTopNotice(context, title: "Can't start rental yet",
///       lines: ['Confirm payment to start'], type: NoticeType.error);
void showTopNotice(BuildContext context,
    {required String title,
    List<String> lines = const [],
    NoticeType type = NoticeType.info}) {
  // Only one notification at a time.
  if (_currentNotice?.mounted ?? false) _currentNotice!.remove();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TopNotice(
      title: title,
      lines: lines,
      type: type,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (_currentNotice == entry) _currentNotice = null;
      },
    ),
  );
  _currentNotice = entry;
  Overlay.of(context).insert(entry);
}

class _TopNotice extends StatefulWidget {
  final String title;
  final List<String> lines;
  final NoticeType type;
  final VoidCallback onDone;

  const _TopNotice({
    required this.title,
    required this.lines,
    required this.type,
    required this.onDone,
  });

  @override
  State<_TopNotice> createState() => _TopNoticeState();
}

class _TopNoticeState extends State<_TopNotice>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 250));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _anim.forward(); // slide in
    _timer = Timer(const Duration(seconds: 3), _close);
  }

  Future<void> _close() async {
    _timer?.cancel();
    if (!mounted) return;
    await _anim.reverse(); // slide out
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    final (Color color, IconData icon) = switch (widget.type) {
      NoticeType.success => (AppColors.green, Icons.check_circle_outline),
      NoticeType.info => (AppColors.blue, Icons.info_outline),
      NoticeType.error => (errorRed, Icons.error_outline),
    };
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -1.5), end: Offset.zero)
            .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutBack)),
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: _close,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border:
                    Border.all(color: color.withValues(alpha: 0.35), width: 1.2),
                boxShadow: [
                  BoxShadow(
                      color: color.withValues(alpha: 0.2),
                      blurRadius: 24,
                      offset: const Offset(0, 8)),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: inter(14,
                                weight: FontWeight.w700, color: color)),
                        for (final line in widget.lines) ...[
                          const SizedBox(height: 4),
                          Text('• $line', style: inter(13, color: color)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
