import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Observador del Navigator que cuenta cuántos `PopupRoute` están
/// activos en la shell, para que `AppLayout` pueda esconder el bottom
/// nav cuando hay un sheet/dialog abierto.
///
/// El conteo se expone vía `isInnerModalOpenProvider` (definido en
/// `app_router.dart`).
class ShellModalObserver extends NavigatorObserver {
  final Ref ref;
  final StateProvider<bool> _flagProvider;
  int _modalCount = 0;

  ShellModalObserver(this.ref, this._flagProvider);

  void _update() {
    Future.microtask(() {
      ref.read(_flagProvider.notifier).state = _modalCount > 0;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _modalCount++;
      _update();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _modalCount--;
      if (_modalCount < 0) _modalCount = 0;
      _update();
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _modalCount--;
      if (_modalCount < 0) _modalCount = 0;
      _update();
    }
  }
}
