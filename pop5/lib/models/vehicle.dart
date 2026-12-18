/// Maps to the `vehicles` table.
class Vehicle {
  final String id; // e.g. 'BK-01', 'SC-02'
  final String type; // 'Bicycle' | 'Scooter' | 'Pushbike' | 'Bubble Stick'
  final double pricePer20Min; // vehicles.rate_per_block
  final double lateRatePer20Min; // vehicles.late_rate_per_block
  final String status; // 'Available' | 'Rented' | 'Maintenance' | 'Not in use'
  final String? photoUrl;
  final String? displayName; // vehicles.display_name (owner-chosen name)

  const Vehicle({
    required this.id,
    required this.type,
    required this.pricePer20Min,
    double? lateRatePer20Min,
    required this.status,
    this.photoUrl,
    this.displayName,
  }) : lateRatePer20Min = lateRatePer20Min ?? pricePer20Min;

  String get name => (displayName != null && displayName!.trim().isNotEmpty)
      ? displayName!.trim()
      : id.toLowerCase().startsWith(type.toLowerCase()) ? id : '$type $id';
  bool get isAvailable => status == 'Available';
  String get typeLabel => type;
  String get statusLabel => switch (status) {
        'Available' => 'Available',
        'Rented' => 'Rented',
        'Not in use' => 'Not in use',
        _ => 'Under maintenance',
      };
  String get priceLabel => 'RM ${pricePer20Min.toStringAsFixed(2)}';
  String get latePriceLabel => 'RM ${lateRatePer20Min.toStringAsFixed(2)}';

  factory Vehicle.fromMap(Map<String, dynamic> m) {
    final rate = (m['rate_per_block'] as num).toDouble();
    final lateRaw = m['late_rate_per_block'];
    return Vehicle(
      id: m['id'] as String,
      type: m['type'] as String,
      pricePer20Min: rate,
      lateRatePer20Min: lateRaw != null ? (lateRaw as num).toDouble() : rate,
      status: m['status'] as String,
      photoUrl: m['photo_url'] as String?,
      displayName: m['display_name'] as String?,
    );
  }
}

enum VehicleSort { lowestPrice, name }

/// State of the C4 filter panel. Defaults match the wireframe.
class VehicleFilter {
  final String? type; // null = All, else any vehicles.type value
  final bool availableOnly;
  final VehicleSort sort;

  const VehicleFilter({
    this.type,
    this.availableOnly = true,
    this.sort = VehicleSort.lowestPrice,
  });

  String get typeLabel => type == null ? 'All types' : vehicleTypePlural(type!);

  VehicleFilter copyWith({
    String? type,
    bool clearType = false,
    bool? availableOnly,
    VehicleSort? sort,
  }) =>
      VehicleFilter(
        type: clearType ? null : (type ?? this.type),
        availableOnly: availableOnly ?? this.availableOnly,
        sort: sort ?? this.sort,
      );
}

/// "Bicycle" -> "Bicycles", "Bubble Stick" -> "Bubble Sticks".
String vehicleTypePlural(String t) => t.endsWith('s') ? t : '${t}s';