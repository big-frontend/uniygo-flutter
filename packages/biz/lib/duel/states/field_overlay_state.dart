
import 'package:resource_data/card_info.dart' as pkg;

import 'duel_notice.dart';
import 'field_card.dart';


const Object _undefined = Object();

/// 场地浮层状态：玩家自己打开的本地查看 UI，不可变快照。
///
/// 与服务器协议无关、不需要回包，随时可被更高优先级的选择窗口挤掉。
/// 卡片检视抽屉（inspector）、区域浏览器（zone browser，墓地/除外/额外）、
/// 阶段菜单（phase menu），以及手牌/场上卡/浏览器卡片的选中态。
///
/// 「玩家自己开的查看浮层」是与对局事实（DuelFieldState，服务器写入）
/// 的本质区别：这些状态完全由本地交互驱动，不来自任何 MSG_* 消息。
class FieldOverlayState {
  const FieldOverlayState({
    this.inspectedCardCode,
    this.inspectedCardInfo,
    this.selectedHandSequence,
    this.selectedMultiCardSequence,
    this.selectedFieldCard,
    this.openMultiCardKey,
    this.showInspector = false,
    this.showPhaseMenu = false,
    this.notice,
    this.noticeTick = 0,
  });

  /// 当前检视的卡片（详情抽屉数据源）。
  final int? inspectedCardCode;
  final pkg.CardInfo? inspectedCardInfo;

  /// 当前选中的手牌下标（手牌操作菜单的锚点）。
  final int? selectedHandSequence;

  /// 区域浏览器中选中的卡片下标（浏览器操作菜单的锚点）。
  final int? selectedMultiCardSequence;

  /// 当前选中的场上卡（场上操作菜单的锚点）。
  final FieldCard? selectedFieldCard;

  /// 当前打开的区域浏览器 key（`self_grave` / `opp_extra` 等）。
  final String? openMultiCardKey;

  final bool showInspector;
  final bool showPhaseMenu;

  /// 当前非阻塞提醒（MSG_MISSED_EFFECT 等）。null = 不显示。
  final DuelNotice? notice;

  /// 提醒序号：每次 showNotice 自增，页面按它重播进场。
  final int noticeTick;

  /// 是否有任何本地弹层处于打开/选中状态。
  bool get hasAnyOverlayOpen =>
      selectedHandSequence != null ||
      selectedMultiCardSequence != null ||
      selectedFieldCard != null ||
      openMultiCardKey != null ||
      showPhaseMenu;

  FieldOverlayState copyWith({
    Object? inspectedCardCode = _undefined,
    Object? inspectedCardInfo = _undefined,
    Object? selectedHandSequence = _undefined,
    Object? selectedMultiCardSequence = _undefined,
    Object? selectedFieldCard = _undefined,
    Object? openMultiCardKey = _undefined,
    bool? showInspector,
    bool? showPhaseMenu,
    Object? notice = _undefined,
    int? noticeTick,
  }) {
    return FieldOverlayState(
      inspectedCardCode: identical(inspectedCardCode, _undefined)
          ? this.inspectedCardCode
          : inspectedCardCode as int?,
      inspectedCardInfo: identical(inspectedCardInfo, _undefined)
          ? this.inspectedCardInfo
          : inspectedCardInfo as pkg.CardInfo?,
      selectedHandSequence: identical(selectedHandSequence, _undefined)
          ? this.selectedHandSequence
          : selectedHandSequence as int?,
      selectedMultiCardSequence:
          identical(selectedMultiCardSequence, _undefined)
          ? this.selectedMultiCardSequence
          : selectedMultiCardSequence as int?,
      selectedFieldCard: identical(selectedFieldCard, _undefined)
          ? this.selectedFieldCard
          : selectedFieldCard as FieldCard?,
      openMultiCardKey: identical(openMultiCardKey, _undefined)
          ? this.openMultiCardKey
          : openMultiCardKey as String?,
      showInspector: showInspector ?? this.showInspector,
      showPhaseMenu: showPhaseMenu ?? this.showPhaseMenu,
      notice: identical(notice, _undefined)
          ? this.notice
          : notice as DuelNotice?,
      noticeTick: noticeTick ?? this.noticeTick,
    );
  }
}
