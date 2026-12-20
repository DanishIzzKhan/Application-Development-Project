import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../theme.dart';
import 'motion.dart';

export 'bike_loader.dart';
export 'motion.dart';

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
}

/// Top floating red-bordered validation alert matching the wireframe style.
void showTopErrorAlert(
  BuildContext context, {
  required String title,
  required List<String> bullets,
}) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  bool isRemoved = false;

  void removeEntry() {
    if (!isRemoved) {
      isRemoved = true;
      entry.remove();
    }
  }

  const errorRed = Color(0xFFDC2626);

  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: MediaQuery.of(ctx).padding.top + 12,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: removeEntry,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: errorRed.withValues(alpha: 0.35), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: errorRed.withValues(alpha: 0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.error_outline, color: errorRed, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: inter(
                          13.5,
                          weight: FontWeight.w700,
                          color: errorRed,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...bullets.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '• $item',
                            style: inter(12.5, color: errorRed),
                          ),
                        ),
                      ),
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

  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 3), removeEntry);
}

/// Header used by most screens: large bold title, round back chip, no border.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? trailing;
  final bool showBack;

  const AppHeader({
    super.key,
    required this.title,
    this.trailing,
    this.showBack = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(61.5);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: 60,
      backgroundColor: AppColors.bg,
      automaticallyImplyLeading: false,
      titleSpacing: showBack ? 4 : 20,
      leadingWidth: showBack ? 64 : 0,
      leading: showBack
          ? Padding(
              padding: const EdgeInsets.only(left: 16, top: 10, bottom: 10),
              child: Pressable(
                onTap: () => Navigator.of(context).maybePop(),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: AppColors.softShadow,
                  ),
                  child: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 16, color: AppColors.ink),
                ),
              ),
            )
          : null,
      title: Text(title, style: inter(21, weight: FontWeight.w800)),
      actions: [
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.tealSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(trailing!,
                    style: inter(12.5,
                        weight: FontWeight.w700, color: AppColors.teal)),
              ),
            ),
          ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1.5),
        child: SizedBox(height: 1.5, width: double.infinity),
      ),
    );
  }
}

OutlineInputBorder _border(Color c, [double w = 1.2]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );

/// Label above a 48px outlined input, as in the wireframe.
/// Shows a password visibility toggle when [obscure] is true.
class AppField extends StatefulWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;

  const AppField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
  });

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  bool _hidden = true;

  @override
  void didUpdateWidget(covariant AppField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.obscure && widget.obscure) {
      _hidden = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isObscured = widget.obscure && _hidden;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: inter(13.5, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextFormField(
          controller: widget.controller,
          obscureText: isObscured,
          enableSuggestions: !widget.obscure,
          autocorrect: !widget.obscure,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          validator: widget.validator,
          style: inter(15),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: inter(15, color: AppColors.hint),
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            enabledBorder: _border(AppColors.divider),
            border: _border(AppColors.divider),
            focusedBorder: _border(AppColors.teal, 1.8),
            errorBorder: _border(AppColors.red),
            focusedErrorBorder: _border(AppColors.red, 1.8),
            suffixIcon: widget.obscure
                ? IconButton(
                    tooltip: _hidden ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: _hidden ? AppColors.text2 : AppColors.teal,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Pressable(
      onTap: enabled ? onPressed : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onPressed == null ? 0.5 : 1,
        child: Container(
          height: 54,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: AppColors.buttonGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.teal.withValues(alpha: 0.32),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: loading
                ? const SizedBox(
                    key: ValueKey('l'),
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(label,
                    key: const ValueKey('t'),
                    style: inter(15.5,
                        weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ),
    );
  }
}

class AppCheckRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String text;

  const AppCheckRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: AppColors.teal,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
              side: const BorderSide(color: AppColors.teal, width: 1.5),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: inter(13, color: AppColors.text2))),
        ],
      ),
    );
  }
}

/// Scrollable column that still lets a Spacer push the last widgets to the bottom.
class FormScroll extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;

  const FormScroll({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: padding,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(minHeight: box.maxHeight - padding.vertical),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Card-shaped frame (ID-card ratio) for IC photo previews, so the whole card
/// is always visible and never stretched or cropped.
class IcFrame extends StatelessWidget {
  final Widget? child;
  const IcFrame({super.key, this.child});

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1.586,
        child: DashedBox(child: child),
      );
}

/// Dashed rounded rectangle (photo / IC upload placeholders).
class DashedBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double radius;
  final Widget? child;

  const DashedBox({
    super.key,
    this.width,
    this.height,
    this.radius = 16,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashPainter(radius),
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  final double radius;
  _DashPainter(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.teal.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rrect =
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius))
            .deflate(0.75);
    final path = Path()..addRRect(rrect);
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.radius != radius;
}

String formatDateTime(DateTime t) {
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final ampm = t.hour >= 12 ? 'PM' : 'AM';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year}  $h12:${two(t.minute)} $ampm';
}
