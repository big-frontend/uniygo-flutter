import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../vfx/vfx_engine.dart';

class VfxLayer extends StatefulWidget {
  final VfxEngine engine;

  const VfxLayer({super.key, required this.engine});

  @override
  State<VfxLayer> createState() => _VfxLayerState();
}

class _VfxLayerState extends State<VfxLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.engine.addListener(_onEngine);
  }

  void _onEngine() {
    if (widget.engine.active && !_running) {
      _running = true;
      _ticker.start();
    }
  }

  void _onTick(Duration _) {
    widget.engine.tick();
    if (!widget.engine.active) {
      _running = false;
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    widget.engine.removeListener(_onEngine);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.engine,
      builder: (context, _) => IgnorePointer(
        child: CustomPaint(
          painter: _VfxPainter(widget.engine),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _VfxPainter extends CustomPainter {
  final VfxEngine engine;

  _VfxPainter(this.engine);

  @override
  void paint(Canvas canvas, Size size) {
    engine.paint(canvas, size);
  }

  @override
  bool shouldRepaint(_VfxPainter old) => true;
}
