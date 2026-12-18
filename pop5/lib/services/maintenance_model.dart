import 'dart:math' as math;

/// AI maintenance model (ADP-199).
///
/// A logistic regression model trained in Google Colab on 2,000 simulated
/// vehicle records (see ai/maintenance_model.ipynb). The shop has no
/// breakdown history yet, so the data was simulated from bike-share
/// maintenance research.
///
/// The numbers below are the LEARNED WEIGHTS printed by the notebook.
/// They were not picked by hand: the model worked them out from the data.
/// To update the model, run the notebook again and copy the new numbers.
class MaintenanceModel {
  // ---- Learned weights (from the notebook, step 7) ----
  static const intercept = -6.5093;
  static const wRentals = 0.0310;
  static const wRideHours = 0.0535;
  static const wIssues = 0.9785;
  static const wDaysSinceService = 0.0277;
  static const wIsBicycle = 0.7583;

  /// Chance (0.0 - 1.0) that the vehicle breaks down in the next 7 days.
  /// All inputs are counted since the vehicle's last service.
  static double breakdownChance({
    required int rentals,
    required double rideHours,
    required int issues,
    required int daysSinceService,
    required bool isBicycle,
  }) {
    // 1. Add up: each input times its weight.
    final score = intercept +
        wRentals * rentals +
        wRideHours * rideHours +
        wIssues * issues +
        wDaysSinceService * daysSinceService +
        wIsBicycle * (isBicycle ? 1 : 0);
    // 2. Sigmoid: turns the score into a chance between 0 and 1.
    return 1 / (1 + math.exp(-score));
  }
}
