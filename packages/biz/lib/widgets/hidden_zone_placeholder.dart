import 'package:flutter/material.dart';

/// 服务端未公开区域的卡背占位；与真正的空区域区分，不尝试加载卡图。
class HiddenZonePlaceholder extends StatelessWidget {
  const HiddenZonePlaceholder({super.key, required this.count, this.color});

  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 54,
          height: 76,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF102331),
            border: Border.all(color: foreground.withValues(alpha: .45)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(Icons.visibility_off_outlined, color: foreground),
        ),
        const SizedBox(height: 12),
        Text(
          '该区域有 $count 张里侧卡片，无法查看',
          textAlign: TextAlign.center,
          style: TextStyle(color: foreground, fontSize: 13),
        ),
      ],
    );
  }
}
