import 'dart:math' as math;

/// Learned weights of one logistic regression model.
class ModelWeights {
  final double intercept;
  final double rentals;
  final double rideHours;
  final double issues;
  final double daysSinceService;

  const ModelWeights({
    required this.intercept,
    required this.rentals,
    required this.rideHours,
    required this.issues,
    required this.daysSinceService,
  });
}

/// AI maintenance models (ADP-199, two models in ADP-213).
///
/// Two logistic regression models trained in Google Colab on simulated
/// data (see ai/maintenance_model.ipynb): one for bicycles and one for
/// kick scooters / push bikes, because they wear out in different ways.
/// The shop has no breakdown history yet, so the data was simulated from
/// bike-share maintenance research.
///
/// The numbers below are the LEARNED WEIGHTS printed by the notebook
/// (step 7). They were not picked by hand: each model worked them out
/// from its data. To update, run the notebook again and copy the new
/// numbers.
class MaintenanceModel {
  // ---- Priority badge from the AI chance (ADP-214) ----
  // A breakdown is worse than a quick check, so these are set low:
  // HIGH = more likely to break than not; MEDIUM = above normal risk
  // (about 1 in 5 simulated scooters and 1 in 3 bicycles broke down).
  static const highChance = 0.50; // 50% or more -> HIGH
  static const mediumChance = 0.20; // 20% to 49% -> MEDIUM

  // ---- Bicycle model: road, MTB, BMX, kids bike ----
  static const bicycle = ModelWeights(
    intercept: -5.9216,
    rentals: 0.0012,
    rideHours: 0.0803,
    issues: 0.9010,
    daysSinceService: 0.0386,
  );

  // ---- Scooter model: kick scooter and push bike ----
  static const scooter = ModelWeights(
    intercept: -6.2111,
    rentals: 0.0641,
    rideHours: 0.0418,
    issues: 0.8212,
    daysSinceService: 0.0132,
  );

  /// Chance (0.0 - 1.0) that the vehicle breaks down in the next 7 days.
  /// Picks the bicycle or scooter model by vehicle type.
  /// All inputs are counted since the vehicle's last service.
  static double breakdownChance({
    required int rentals,
    required double rideHours,
    required int issues,
    required int daysSinceService,
    required bool isBicycle,
  }) {
    final w = isBicycle ? bicycle : scooter;
    // 1. Add up: each input times its weight.
    final score = w.intercept +
        w.rentals * rentals +
        w.rideHours * rideHours +
        w.issues * issues +
        w.daysSinceService * daysSinceService;
    // 2. Sigmoid: turns the score into a chance between 0 and 1.
    return 1 / (1 + math.exp(-score));
  }
}
