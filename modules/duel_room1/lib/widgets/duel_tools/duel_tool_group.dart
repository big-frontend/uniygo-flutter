import 'package:flutter/material.dart';

/// 单个工具按钮。
///
/// 工具的 `icon`/`label` 决定渲染；需要徽标（如未读消息）时传 [badgeCount]。
@immutable
class DuelTool {
  const DuelTool({
    required this.id,
    required this.icon,
    required this.color,
    this.tooltip,
    this.onTap,
    this.badgeCount = 0,
    this.enabled = true,
    this.disabledColor,
    this.builder,
  });

  /// 工具唯一标识（同时用作按钮 Key；兼容旧测试取 `duel-log-button`）。
  final String id;
  final IconData icon;
  final Color color;
  final String? tooltip;

  /// 为空或 [enabled] 为 false 时按钮禁用。
  final VoidCallback? onTap;

  /// 徽标数量；>0 时显示。
  final int badgeCount;

  /// 为 false 时按禁用态渲染（例如占位功能「自动托管」）。
  final bool enabled;

  /// 禁用态图标颜色；缺省用 [color]。
  final Color? disabledColor;

  /// 完全自定义按钮（如带菜单的连锁响应）；提供时忽略 [icon]/[onTap]/[tooltip]。
  final WidgetBuilder? builder;
}

/// 工具组：一组按统一方向排列的工具，组与组之间独立定位。
///
/// 组内工具同色、等宽（48px 基准，继承所在 `IconButtonTheme`），
/// 排列方向由组自己声明（[DuelToolGroupLayout.vertical] 垂直 /
/// [DuelToolGroupLayout.horizontal] 水平）。
@immutable
class DuelToolGroup {
  const DuelToolGroup({
    required this.id,
    this.tools = const [],
    this.layout = DuelToolGroupLayout.horizontal,
  });

  /// 组唯一标识（用作组容器 Key：`duel-tool-group-$id`）。
  final String id;
  final List<DuelTool> tools;
  final DuelToolGroupLayout layout;

  DuelToolGroup copyWith({List<DuelTool>? tools, DuelToolGroupLayout? layout}) {
    return DuelToolGroup(
      id: id,
      tools: tools ?? this.tools,
      layout: layout ?? this.layout,
    );
  }
}

/// 工具组排列方向。
enum DuelToolGroupLayout { horizontal, vertical }

/// 把 [DuelTool] 渲染成按钮。
Widget duelToolButton(DuelTool tool) {
  if (tool.builder != null) {
    return KeyedSubtree(
      key: ValueKey('duel-tool-${tool.id}'),
      child: Builder(builder: tool.builder!),
    );
  }
  final icon = tool.badgeCount > 0
      ? Badge.count(
          count: tool.badgeCount,
          isLabelVisible: tool.badgeCount > 0,
          child: Icon(
            tool.icon,
            color: tool.enabled
                ? tool.color
                : (tool.disabledColor ?? tool.color),
          ),
        )
      : Icon(
          tool.icon,
          color: tool.enabled ? tool.color : (tool.disabledColor ?? tool.color),
        );
  final button = IconButton(
    key: ValueKey(tool.id),
    tooltip: tool.tooltip,
    onPressed: tool.enabled ? tool.onTap : null,
    icon: icon,
  );
  // 点击聊天按钮时由按钮自己切换输入框，避免按下时先触发 onTapOutside。
  return tool.id == 'chat' ? TextFieldTapRegion(child: button) : button;
}

/// 渲染一个工具组：按 [DuelToolGroup.layout] 组装 [Row] / [Column]。
///
/// 调用方（`Positioned`）需给组显式的设计宽/高约束（如 `width: 48`），
/// 否则无界约束下 [Row]/[Column] 会被拉伸而不是收缩到内容尺寸。
Widget duelToolGroup(DuelToolGroup group, {Key? key}) {
  final children = [for (final tool in group.tools) duelToolButton(tool)];
  final child = group.layout == DuelToolGroupLayout.vertical
      ? Column(mainAxisSize: MainAxisSize.min, children: children)
      : Row(mainAxisSize: MainAxisSize.min, children: children);
  return KeyedSubtree(
    key: key ?? ValueKey('duel-tool-group-${group.id}'),
    child: group.id == 'system'
        ? child
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xf0233e4b), Color(0xf0081522)],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: group.id == 'chain'
                    ? const Color(0x8059dce6)
                    : const Color(0x807f9cac),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x50000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: child,
          ),
  );
}
