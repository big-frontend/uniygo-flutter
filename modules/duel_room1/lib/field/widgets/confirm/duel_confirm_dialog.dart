import 'package:flutter/material.dart';

import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:duel_room1/field/widgets/confirm/confirm_cards_panel.dart';
import 'package:duel_room1/field/widgets/confirm/confirm_floating_card.dart';
import 'package:duel_room1/duel_room_layout.dart';

Rect clampFloatingCardRect(Rect desired, Rect safeRect) {
  final width = desired.width.clamp(0.0, safeRect.width).toDouble();
  final height = desired.height.clamp(0.0, safeRect.height).toDouble();
  final left = desired.left
      .clamp(safeRect.left, safeRect.right - width)
      .toDouble();
  final top = desired.top
      .clamp(safeRect.top, safeRect.bottom - height)
      .toDouble();
  return Rect.fromLTWH(left, top, width, height);
}

/// 确认展示弹层：按外部传入的 cardConfirm 子状态决定呈现方式（确认卡列表
/// 停靠面板 / 卡组顶·额外卡组顶浮动卡片，二者可同时）并组装具体确认组件。
///
/// 确认消息只展示、不回包、**不阻塞对局**（区别于选择窗口）：
/// 卡列表面板是右停靠的非模态面板（[ConfirmCardsPanel]），面板外点击
/// 穿透到场地；关闭分发（dismissConfirmPanel）由页面经 [onDismiss] 注入。
/// 卡名解析由页面注入 [cardNameBuilder]。浮动卡片的定位需要场地槽位的屏幕
/// 坐标，由页面注入 [slotRectOf] 查询闭包（Flame 锚点更新不走页面重建，
/// 传值会过期，闭包在 build 时读取最新锚点）。
///
/// 本组件是纯展示组件：数据与回调全部来自 props，provider 读取在调用方
/// （duel_field_page.dart 的 Consumer）完成。
/// 对照 duel_room2 的 field/duel_field_page.dart 内联实现。
/// 页面在 Stack 中直接插入本组件：无活跃确认时渲染空盒子；
/// 有确认时 Positioned.fill 铺满（bare Stack 无命中子节点时不挡点击，
/// 两个确认组件都自身可点、空白处穿透）。
class DuelConfirmDialog extends StatelessWidget {
  const DuelConfirmDialog({
    super.key,
    required this.slotRectOf,
    required this.panel,
    required this.floatPreviewCodes,
    required this.floatPreviewOwner,
    required this.floatPreviewIsExtra,
    required this.floatPreviewIndex,
    required this.isFloatPreview,
    required this.myController,
    required this.cardNameBuilder,
    required this.onDismiss,
    this.onInspectCard,
    this.onInspectPanelCard,
    this.showConfirmPanel = true,
    this.showFloatingPreview = true,
  });

  /// 区域槽位（如 `self_deck`/`opp_extra`）的屏幕坐标查询；
  /// 锚点未就绪时返回 null，浮动卡片退到角落兜底位。
  final Rect? Function(String zoneKey) slotRectOf;

  /// 确认卡列表面板（cardConfirm.confirmPanel）；null 表示没有面板。
  final ConfirmPanel? panel;

  /// 卡组顶 / 额外卡组顶浮动预览的卡密列表。
  final List<int> floatPreviewCodes;

  /// 浮动预览归属的玩家编号（引擎 controller 原值）。
  final int floatPreviewOwner;

  /// 浮动预览来自额外卡组（否则来自卡组顶）。
  final bool floatPreviewIsExtra;

  /// 浮动预览当前展示的卡下标（由 notifier 计时推进）。
  final int floatPreviewIndex;

  /// 是否处于 decktop/extratop 浮动预览阶段。
  final bool isFloatPreview;

  /// 己方控制者编号（duelBoard 子状态），用于判定浮卡归属。
  final int myController;

  /// 卡名解析（页面注入：duelCardInfoProvider.getCardInfo）。
  final String Function(int code) cardNameBuilder;

  /// 关闭当前确认展示（cardConfirm.dismissConfirmPanel）。
  final VoidCallback onDismiss;

  /// 点击确认卡查看详情（与 DuelSelectPrompt 同一检视链路）；
  /// 为 null 时卡片不响应点击。
  final void Function(int code)? onInspectCard;
  final void Function(int code)? onInspectPanelCard;
  final bool showConfirmPanel;
  final bool showFloatingPreview;

  @override
  Widget build(BuildContext context) {
    final visiblePanel = showConfirmPanel ? panel : null;
    final visiblePreview = showFloatingPreview && isFloatPreview;
    if (visiblePanel == null && !visiblePreview) return const SizedBox.shrink();
    return Positioned.fill(
      child: Stack(
        children: [
          if (visiblePanel != null)
            ConfirmCardsPanel(
              // 按 ConfirmPanel 实例换 key：每次新确认重播进场动画。
              key: ObjectKey(visiblePanel),
              title: visiblePanel.title,
              codes: visiblePanel.codes,
              cardNameBuilder: cardNameBuilder,
              onDismiss: onDismiss,
              onInspectCard: onInspectPanelCard ?? onInspectCard,
            ),
          // 下标越界（codes 变短等瞬态）时不渲染，避免 RangeError。
          if (visiblePreview && floatPreviewIndex < floatPreviewCodes.length)
            _buildFloatPreview(context),
        ],
      ),
    );
  }

  /// 卡组顶/额外顶的逐张浮动预览：锚定对应区域槽位上方，
  /// 锚点未就绪时退到己方右下/对方右上的角落兜底位。
  Widget _buildFloatPreview(BuildContext context) {
    final spec = DuelRoomLayout.of(context);
    final isSelf = floatPreviewOwner == myController;
    final zoneKey = floatPreviewIsExtra
        ? (isSelf ? 'self_extra' : 'opp_extra')
        : (isSelf ? 'self_deck' : 'opp_deck');
    final zoneRect = slotRectOf(zoneKey);

    // 浮卡比原先多了一行「卡组顶部/额外卡组顶部」来源标签。
    final s = spec.uiScale;
    final size = Size(150 * s, 310 * s);
    late final Rect desiredRect;
    if (zoneRect != null) {
      desiredRect = Rect.fromLTWH(
        zoneRect.center.dx - size.width / 2,
        zoneRect.top - size.height,
        size.width,
        size.height,
      );
    } else {
      if (isSelf) {
        desiredRect = Rect.fromLTWH(
          spec.safeRect.right - size.width - 30,
          spec.safeRect.bottom - size.height - 30,
          size.width,
          size.height,
        );
      } else {
        desiredRect = Rect.fromLTWH(
          spec.safeRect.right - size.width - 30,
          spec.safeRect.top + 120,
          size.width,
          size.height,
        );
      }
    }
    final rect = clampFloatingCardRect(desiredRect, spec.safeRect);

    return Positioned.fromRect(
      rect: rect,
      child: ConfirmFloatingCard(
        codes: floatPreviewCodes,
        // 当前展示下标由 notifier 计时推进（每卡 750ms + 500ms 收尾），
        // 组件自身不再持有逐张计时与自动关闭逻辑。
        currentIndex: floatPreviewIndex,
        title: floatPreviewIsExtra ? '额外卡组顶部' : '卡组顶部',
        cardNameBuilder: cardNameBuilder,
        onDismiss: onDismiss,
        onInspectCard: onInspectCard,
      ),
    );
  }
}
