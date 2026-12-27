// Adaptador del shell: no contiene otra pantalla ni duplica la lógica de caja.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/workspace_state.dart';

import '../repositories/cash_repository.dart';
import 'cash_screen.dart';

mixin RegisterModule on WorkspaceState {
  bool cashRouteActive = false;
  CashRepository get cashRepository => CashRepository(s);

  @override
  Future<void> shift(String name) => openCashScreen(initialBox: name, forCheckout: s.session(name) == null);

  /// Solo al cobrar sin caja abierta: se abre encima y vuelve al cobro.
  Future<void> openCashScreen({String? initialBox, bool forCheckout = false}) async {
    if (cashRouteActive) return;
    cashRouteActive = true;
    photos.setAllowed(false);
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => CashScreen(
        repo: cashRepository, onSave: save, initialBox: initialBox, returnAfterOpen: forCheckout,
      )));
    } finally {
      cashRouteActive = false;
      if (mounted) {
        photos.setAllowed(foreground && !busy && page != 1 && page != 8);
        refresh();
      }
    }
  }

  @override
  Widget register() => CashScreen(repo: cashRepository, onSave: save, embedded: true);
}
