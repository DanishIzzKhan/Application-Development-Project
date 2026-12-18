import 'package:flutter/material.dart';

import '../models/vehicle.dart';
import '../theme.dart';

/// Vehicle picture used on C3 (cards) and C5.
///   1. the owner's photo (vehicles.photo_url), if there is one
///   2. else a default picture for the type: assets/images/bicycle.png,
///      scooter.png or vehicle.png
///   3. else an icon (so nothing breaks while the images are not added yet)
class VehiclePhoto extends StatelessWidget {
  final Vehicle vehicle;
  final double? width;
  final double? height;
  final double radius;

  /// contain = the whole vehicle is visible (nothing cut off or zoomed in).
  final BoxFit fit;

  const VehiclePhoto({
    super.key,
    required this.vehicle,
    this.width,
    this.height,
    this.radius = 10,
    this.fit = BoxFit.contain,
  });

  String get _asset {
    final t = vehicle.type.toLowerCase();
    if (t.contains('scooter')) return 'assets/images/scooter.png';
    if (t.contains('bicycle') || t.contains('bike')) {
      return 'assets/images/bicycle.png';
    }
    return 'assets/images/vehicle.png';
  }

  IconData get _icon => vehicle.type.toLowerCase().contains('scooter')
      ? Icons.electric_scooter
      : Icons.pedal_bike;

  Widget _iconBox() => Container(
        color: AppColors.surface,
        alignment: Alignment.center,
        child: Icon(_icon, size: 40, color: AppColors.text2),
      );

  Widget _defaultImage() => Image.asset(
        _asset,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => _iconBox(),
      );

  @override
  Widget build(BuildContext context) {
    final url = vehicle.photoUrl;
    final Widget image = (url != null && url.isNotEmpty)
        ? Image.network(
            url,
            fit: fit,
            width: width,
            height: height,
            errorBuilder: (_, __, ___) => _defaultImage(),
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : Container(
                    color: AppColors.surface,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: AppColors.dark),
                    ),
                  ),
          )
        : _defaultImage();

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: ColoredBox(
          color: AppColors.surface,
          child: Center(child: image),
        ),
      ),
    );
  }
}

