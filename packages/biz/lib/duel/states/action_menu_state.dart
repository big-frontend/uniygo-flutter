import 'dart:ui';

import 'field_card.dart';

/// 当前打开的「卡片 / 阶段」菜单。
///
/// 用 sealed 联合体而不是一组可空字段：菜单天然**互斥**（同一时刻最多一个），
/// 单值 + 类型系统能把「漏关一个」这类 bug 挡在编译期。
///
/// 只描述「开着哪个 + 锚在哪」；菜单条目（能点哪些）由
/// menu_provider.dart 的派生 provider 计算，属于 view-model 层。
sealed class OpenMenu {
  const OpenMenu();
}

/// 阶段菜单（点右侧阶段导轨上的阶段灯弹出）。
final class PhaseMenu extends OpenMenu {
  const PhaseMenu();
}

/// 手牌操作菜单：锚在 [sequence] 这张手牌上。
final class HandMenu extends OpenMenu {
  const HandMenu(this.sequence);

  final int sequence;
}

/// 场上卡操作菜单：锚在 [card] 这张卡上。
final class FieldMenu extends OpenMenu {
  const FieldMenu(this.card);

  final FieldCard card;
}

/// 操作菜单条目：标签 + 点击回调。
/// 由业务侧（store / resolver）构建，UI 组件只负责渲染与触发回调。
class ActionMenuEntry {
  final String label;
  final String? summary;
  final VoidCallback onTap;

  const ActionMenuEntry({
    required this.label,
    required this.onTap,
    this.summary,
  });
}
