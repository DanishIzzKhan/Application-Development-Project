import 'dart:async';

import 'package:flutter/material.dart';

/// Which owner tab is on screen (OwnerShell sets it). Tabs live in an
/// IndexedStack, so a hidden tab must not keep refreshing in the background.
final ValueNotifier<int> ownerTab = ValueNotifier<int>(0);

/// Quietly reloads a screen's data every few seconds while it is visible,
/// without a spinner. Use it on a State:
///
///   class _XState extends State<X> with AutoRefresh<X> {
///     initState:  _load(); startAutoRefresh();
///     dispose:    stopAutoRefresh();
///     Future<void> silentRefresh() => _load(silent: true);
///   }
///
/// Owner tab screens also override [ownerTabIndex]: they then reload the
/// moment their tab is selected, and pause while another tab is showing.
mixin AutoRefresh<T extends StatefulWidget> on State<T> {
  Timer? _autoTimer;
  bool _autoBusy = false;

  /// Reload without a spinner and without showing an error.
  Future<void> silentRefresh();

  Duration get autoRefreshEvery => const Duration(seconds: 15);

  /// Owner bottom-bar tab number, or null for a normal screen.
  int? get ownerTabIndex => null;

  void startAutoRefresh() {
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(autoRefreshEvery, (_) => _autoTick());
    if (ownerTabIndex != null) ownerTab.addListener(_onOwnerTab);
  }

  void stopAutoRefresh() {
    _autoTimer?.cancel();
    _autoTimer = null;
    ownerTab.removeListener(_onOwnerTab);
  }

  void _onOwnerTab() {
    if (ownerTab.value == ownerTabIndex) _autoTick();
  }

  Future<void> _autoTick() async {
    if (!mounted || _autoBusy) return;
    // another page, dialog or sheet is covering this screen
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    // another owner tab is showing
    final idx = ownerTabIndex;
    if (idx != null && ownerTab.value != idx) return;
    // app is in the background
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;

    _autoBusy = true;
    try {
      await silentRefresh();
    } catch (_) {
      // a failed background refresh keeps what is already on screen
    } finally {
      _autoBusy = false;
    }
  }
}
