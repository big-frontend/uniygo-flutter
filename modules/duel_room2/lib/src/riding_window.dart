import 'dart:async';

import 'package:biz/settings/duel_room_renderer.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Scope the native window change to the route, including room reconnects.
/// Hosts without a window channel still use the entire available surface.
class RidingWindow extends StatefulWidget {
  const RidingWindow({super.key, required this.child});
  final Widget child;

  @override
  State<RidingWindow> createState() => _RidingWindowState();
}

class _RidingWindowState extends State<RidingWindow> {
  static const _channel = OptionalMethodChannel('uniygo/riding-window');
  static int _routes = 0;
  final _native = DuelRoomRenderer.ridingAvailable;

  @override
  void initState() {
    super.initState();
    if (_native && ++_routes == 1) {
      unawaited(_channel.invokeMethod<void>('setActive', true));
    }
  }

  @override
  void dispose() {
    if (_native && --_routes == 0) {
      unawaited(_channel.invokeMethod<void>('setActive', false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withNoTextScaling(child: widget.child);
}
