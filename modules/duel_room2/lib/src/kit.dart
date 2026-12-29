import 'package:flutter/material.dart';

const ice = Color(0xff56f6ff);
const amber = Color(0xffffae67);
const silver = Color(0xffc9d9ec);
const midnight = Color(0xf5091427);
const ink = Color(0xff04152a);
const white = Colors.white;

TextStyle type(
  double size, {
  Color color = white,
  FontWeight weight = FontWeight.w700,
  double tracking = 0,
  double height = 1.15,
  bool italic = false,
}) => TextStyle(
  color: color,
  fontSize: size,
  fontWeight: weight,
  letterSpacing: tracking,
  height: height,
  fontStyle: italic ? FontStyle.italic : FontStyle.normal,
);

TextStyle number(double size, [Color color = white]) =>
    type(size, color: color, weight: FontWeight.w900, italic: true, height: 1);

/// Cuts opposing corners, mirroring the angle of the track barriers.
class CutCorners extends CustomClipper<Path> {
  const CutCorners(this.cut);
  final double cut;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(cut, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - cut)
    ..lineTo(size.width - cut, size.height)
    ..lineTo(0, size.height)
    ..lineTo(0, cut)
    ..close();

  @override
  bool shouldReclip(CutCorners oldClipper) => oldClipper.cut != cut;
}

class Plate extends StatelessWidget {
  const Plate({
    super.key,
    required this.child,
    this.cut = 12,
    this.color = midnight,
    this.edge = const Color(0x729dbddb),
    this.gradient,
  });

  final Widget child;
  final double cut;
  final Color color;
  final Color edge;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: CutCorners(cut),
    child: ColoredBox(
      color: edge,
      child: Padding(
        padding: const EdgeInsets.all(1.2),
        child: ClipPath(
          clipper: CutCorners(cut - .7),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, gradient: gradient),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class RideButton extends StatelessWidget {
  const RideButton(
    this.label, {
    super.key,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.height = 64,
    this.width,
    this.vertical = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool vertical;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final active = primary && onTap != null;
    final foreground = active
        ? ink
        : onTap == null
        ? silver
        : white;
    final content = [
      if (icon != null)
        Icon(icon, size: vertical ? 28 : 26, color: active ? ink : ice),
      if (icon != null) SizedBox(width: 11, height: vertical ? 4 : 0),
      Text(
        label,
        style: type(
          vertical
              ? 17
              : active
              ? 26
              : 21,
          color: foreground,
          tracking: 1.1,
          weight: FontWeight.w800,
        ),
      ),
      if (active)
        const Padding(
          padding: EdgeInsets.only(left: 14),
          child: Icon(Icons.keyboard_double_arrow_right, size: 33, color: ink),
        ),
    ];
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: SizedBox(
        width: width,
        height: height,
        child: Plate(
          cut: vertical ? 9 : 14,
          color: onTap == null
              ? const Color(0xee303b4d)
              : const Color(0xe3071427),
          edge: active ? white : const Color(0x9997becf),
          gradient: active
              ? const LinearGradient(
                  colors: [Color(0xffaafff9), ice, Color(0xff13c8fa)],
                )
              : null,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              hoverColor: Colors.white24,
              splashColor: Colors.white38,
              child: Center(
                child: Flex(
                  direction: vertical ? Axis.vertical : Axis.horizontal,
                  mainAxisSize: MainAxisSize.min,
                  children: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Image art(String name, {BoxFit fit = BoxFit.cover}) => Image.asset(
  'assets/$name.webp',
  package: 'duel_room2',
  fit: fit,
  gaplessPlayback: true,
);

/// The illustrations share a single decoded image in Flutter's image cache.
class ArtTile extends StatelessWidget {
  const ArtTile(this.index, {super.key, this.portrait = false});
  final int index;
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final columns = portrait ? 2 : 3;
    final rows = portrait ? 1 : 2;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox.square(
          dimension: 200,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.translate(
                offset: Offset(
                  -201.0 * (index % columns),
                  -201.0 * (index ~/ columns),
                ),
                child: SizedBox(
                  width: 201.0 * columns,
                  height: 201.0 * rows,
                  child: art(portrait ? 'riders' : 'cards', fit: BoxFit.fill),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
