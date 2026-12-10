import 'package:resource_data/card_info.dart' as pkg;


const Object _undefined = Object();

/// 检视浮层状态：卡片详情检查器 + 多卡检查器（原区域浏览器）。
///
/// 两者都是「玩家自己打开的查看 UI」：不来自服务器消息、不需要回包、
/// 可随时被更高优先级的窗口挤掉；与操作菜单（action_menu_state.dart）
/// 的区别是——菜单互斥且带可执行动作，检视面板只读、可同时与菜单共存。
///
/// 非阻塞提醒不在这里：它是服务端事件的只读呈现，与战报同层
/// （见 [DuelLogNotifier.showNotice] / [DuelLogState.notice]）。
class InspectorState {
  const InspectorState({
    this.inspectedCardCode,
    this.inspectedCardInfo,
    this.showInspector = false,
    this.multiCardKey,
    this.selectedMultiCardSequence,
  });

  /// 卡片详情检查器当前展示的卡。
  final int? inspectedCardCode;
  final pkg.CardInfo? inspectedCardInfo;
  final bool showInspector;

  /// 多卡检查器打开的区域（self_grave / opp_extra 等）。
  final String? multiCardKey;

  /// 多卡检查器里选中的卡片 sequence（驱动动作条）。
  final int? selectedMultiCardSequence;

  /// 是否有检视类面板打开（点击穿透抑制 / 返回键拦截用）。
  bool get hasOpenPanel => showInspector || multiCardKey != null;

  InspectorState copyWith({
    Object? inspectedCardCode = _undefined,
    Object? inspectedCardInfo = _undefined,
    bool? showInspector,
    Object? multiCardKey = _undefined,
    Object? selectedMultiCardSequence = _undefined,
  }) {
    return InspectorState(
      inspectedCardCode: identical(inspectedCardCode, _undefined)
          ? this.inspectedCardCode
          : inspectedCardCode as int?,
      inspectedCardInfo: identical(inspectedCardInfo, _undefined)
          ? this.inspectedCardInfo
          : inspectedCardInfo as pkg.CardInfo?,
      showInspector: showInspector ?? this.showInspector,
      multiCardKey: identical(multiCardKey, _undefined)
          ? this.multiCardKey
          : multiCardKey as String?,
      selectedMultiCardSequence: identical(selectedMultiCardSequence, _undefined)
          ? this.selectedMultiCardSequence
          : selectedMultiCardSequence as int?,
    );
  }
}
