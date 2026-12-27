/// 房间规则面板（好友对战 / 人机对决 / 自由房间共用）。
///
/// 面板只负责渲染通用条目：选项行由 [RuleRowSpec] 描述（普通行在面板内展开
/// 列表，数值行走滚轮拨盘弹窗），勾选项由 [RuleCheckSpec] 描述。具体展示
/// 哪些条目由调用方决定，便于各页签扩展。
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:ygo_settings/theme/duel_controls.dart';
import 'package:ygo_settings/theme/duel_sound.dart';
import 'package:ygo_settings/theme/duel_theme.dart';
import '../models/rule_row_spec.dart';

export '../models/rule_row_spec.dart';
export '../models/room_rule_config.dart';

class RoomRulePanel extends StatefulWidget {
  const RoomRulePanel({
    super.key,
    required this.title,
    required this.rows,
    this.checks = const [],
    this.collapsed = false,
    this.checksTop = 232,
    this.height = 276,
    this.onToggleCollapsed,
    this.note,
    this.titleTooltip,
    this.left = 644,
    this.top = 52,
    this.width = 184,
  });

  final String title;

  /// 标题旁 ? 的点击说明（如 408 环境说明）；为空时不显示。
  final String? titleTooltip;
  final List<RuleRowSpec> rows;
  final List<RuleCheckSpec> checks;
  final bool collapsed;
  final double checksTop;
  final double height;
  final VoidCallback? onToggleCollapsed;

  /// 面板底部说明（如「规则由环境锁定 · 不可修改」）；为空时不占行。
  final String? note;

  final double left;
  final double top;
  final double width;

  @override
  State<RoomRulePanel> createState() => _RoomRulePanelState();
}

class _RuleRow {
  const _RuleRow(this.spec, this.top);

  final RuleRowSpec spec;
  final double top;
}

class _RoomRulePanelState extends State<RoomRulePanel> {
  String? _openKey;

  @override
  Widget build(BuildContext context) {
    // 没有折叠回调就不显示「收起/展开」。
    final collapsible = widget.onToggleCollapsed != null;
    final collapsed = widget.collapsed && collapsible;
    var top = 36.0;
    final rows = <Widget>[];
    final optionRows = <_RuleRow>[];
    for (final spec in widget.rows) {
      final row = _RuleRow(spec, top);
      optionRows.add(row);
      rows.addAll(_textRow(row));
      top += 24;
    }

    _RuleRow? openRow;
    if (!collapsed) {
      for (final row in optionRows) {
        if (!row.spec.wheel &&
            row.spec.key == _openKey &&
            row.spec.onSelected != null &&
            row.spec.options.isNotEmpty) {
          openRow = row;
          break;
        }
      }
    }

    final checks = <Widget>[];
    for (var i = 0; i < widget.checks.length; i++) {
      final line = i ~/ 2;
      checks.add(
        _checkRow(
          widget.checks[i],
          i.isEven ? 12 : 96,
          widget.checksTop + line * 18,
        ),
      );
    }

    return Positioned(
      left: widget.left,
      top: widget.top,
      width: widget.width,
      height: collapsed ? 36 : widget.height,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF080F19),
          border: Border.all(color: DuelColors.borderPanel),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Stack(
          children: [
            _header(collapsed, collapsible),
            if (!collapsed) ...[
              Positioned(
                left: 12,
                top: 28,
                width: 160,
                child: Container(height: 1, color: DuelColors.divider),
              ),
              ...rows,
              ...checks,
              if (widget.note != null)
                Positioned(
                  left: 12,
                  top: 36 + widget.rows.length * 24 + 4,
                  width: widget.width - 24,
                  child: Text(
                    widget.note!,
                    style: DuelType.sans(7.5, color: DuelColors.textGhost),
                  ),
                ),
              if (openRow != null) _optionsOverlay(openRow),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(bool collapsed, bool collapsible) {
    return Stack(
      children: [
        Positioned(
          left: 12,
          top: 10,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.title, style: DuelType.sans(11, height: 1.2)),
              if (widget.titleTooltip != null) ...[
                const SizedBox(width: 3),
                _tooltip(
                  key: const ValueKey('rule-title-tip'),
                  message: widget.titleTooltip!,
                  boxSize: 18,
                  iconSize: 11,
                  fontSize: 8,
                ),
              ],
            ],
          ),
        ),
        if (collapsible)
          Positioned(
            right: 12,
            top: 12,
            child: DuelHit(
              onTap: () {
                _openKey = null;
                widget.onToggleCollapsed?.call();
              },
              child: Text(
                collapsed ? '展开 ›' : '收起 ›',
                style: DuelType.sans(8, color: DuelColors.textGhost),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickWheel(RuleRowSpec spec) async {
    final initial = spec.selected.clamp(0, spec.options.length - 1);
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => _RuleWheelDialog(
        wheelKey: spec.key,
        title: spec.label,
        options: spec.options,
        initialIndex: initial,
      ),
    );
    if (picked != null && picked != initial) {
      spec.onSelected?.call(picked);
    }
  }

  List<Widget> _textRow(_RuleRow row) {
    final spec = row.spec;
    final selectable = spec.onSelected != null && spec.options.isNotEmpty;
    final safeIndex = spec.options.isEmpty
        ? 0
        : spec.selected.clamp(0, spec.options.length - 1);
    return [
      Positioned(
        left: 12,
        top: row.top + 6,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              spec.label,
              style: DuelType.sans(8, color: DuelColors.textFaint),
            ),
            if (spec.tooltip != null) ...[
              const SizedBox(width: 3),
              _tooltipTip(spec),
            ],
          ],
        ),
      ),
      Positioned(
        left: 72,
        top: row.top,
        width: 100,
        height: 22,
        child: DuelHit(
          onTap: selectable
              ? () {
                  DuelSounds.tabSwitch();
                  if (spec.wheel) {
                    setState(() => _openKey = null);
                    _pickWheel(spec);
                  } else {
                    setState(() {
                      _openKey = _openKey == spec.key ? null : spec.key;
                    });
                  }
                }
              : null,
          child: _valueBox(
            spec.options.isEmpty ? '加载中…' : spec.options[safeIndex],
            arrow: selectable,
          ),
        ),
      ),
    ];
  }

  /// 标签旁的 `?`：点击后弹出规则注释说明。
  Widget _tooltipTip(RuleRowSpec spec) => _tooltip(
    key: ValueKey('rule-tip-${spec.key}'),
    message: spec.tooltip!,
    boxSize: 16,
    iconSize: 10,
    fontSize: 7,
  );

  Widget _tooltip({
    required Key key,
    required String message,
    required double boxSize,
    required double iconSize,
    required double fontSize,
  }) {
    return Tooltip(
      key: key,
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 8),
      preferBelow: false,
      margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      textStyle: DuelType.sans(12, color: DuelColors.textPrimary, height: 1.6),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1723),
        border: Border.all(color: DuelColors.accent.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SizedBox(
        width: boxSize,
        height: boxSize,
        child: Center(
          child: Container(
            width: iconSize,
            height: iconSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: DuelColors.textGhost),
            ),
            child: Text(
              '?',
              style: DuelType.sans(
                fontSize,
                color: DuelColors.textGhost,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _optionsOverlay(_RuleRow row) {
    const itemHeight = 20.0;
    final spec = row.spec;
    final maxHeight = widget.height - 8;
    final fullHeight = spec.options.length * itemHeight + 2;
    final listHeight = fullHeight > maxHeight ? maxHeight : fullHeight;
    var listTop = row.top + 22;
    if (listTop + listHeight > widget.height - 4) {
      listTop = row.top - listHeight;
    }
    if (listTop < 4) listTop = 4;
    final maxTop = widget.height - listHeight - 4;
    if (maxTop >= 4 && listTop > maxTop) listTop = maxTop;

    final selected = spec.selected.clamp(0, spec.options.length - 1);
    return Positioned(
      left: 72,
      top: listTop,
      width: 100,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1723),
          border: Border.all(color: DuelColors.accent),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < spec.options.length; i++)
                DuelHit(
                  key: ValueKey('rule-option-${spec.key}-$i'),
                  onTap: () {
                    DuelSounds.tabSwitch();
                    setState(() => _openKey = null);
                    spec.onSelected!(i);
                  },
                  child: Container(
                    height: itemHeight,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    color: i == selected
                        ? DuelColors.accent.withValues(alpha: 0.12)
                        : Colors.transparent,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            spec.options[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DuelType.sans(
                              8.5,
                              color: i == selected
                                  ? DuelColors.accent
                                  : DuelColors.textPrimary,
                            ),
                          ),
                        ),
                        if (i == selected)
                          Text(
                            '✓',
                            style: DuelType.sans(8, color: DuelColors.accent),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _valueBox(String text, {bool arrow = false}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A121C),
        border: Border.all(color: DuelColors.border),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 6,
            right: arrow ? 18 : 6,
            top: 5,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DuelType.sans(8.5, color: DuelColors.textPrimary),
            ),
          ),
          if (arrow)
            Positioned(
              right: 6,
              top: 5,
              child: Text(
                '▾',
                style: DuelType.latin(7, color: DuelColors.textGhost),
              ),
            ),
        ],
      ),
    );
  }

  Widget _checkRow(RuleCheckSpec spec, double left, double top) {
    return Positioned(
      left: left,
      top: top,
      child: DuelHit(
        key: ValueKey('rule-check-' + spec.key),
        onTap: () {
          DuelSounds.tabSwitch();
          spec.onChanged(!spec.value);
        },
        child: Row(
          children: [
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: spec.value ? DuelColors.accent : Colors.transparent,
                border: Border.all(
                  color: spec.value
                      ? DuelColors.accent
                      : const Color(0xFF3A4A5E),
                ),
              ),
              alignment: Alignment.center,
              child: spec.value
                  ? const Text(
                      '✓',
                      style: TextStyle(
                        fontSize: 7,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: DuelColors.inkOnAccent,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 5),
            Text(
              spec.label,
              style: DuelType.sans(7.5, color: DuelColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// 数值类规则的滚轮拨盘弹窗：在原生屏幕尺寸下渲染，避免在缩小的面板里输入。
class _RuleWheelDialog extends StatefulWidget {
  const _RuleWheelDialog({
    required this.wheelKey,
    required this.title,
    required this.options,
    required this.initialIndex,
  });

  final String wheelKey;
  final String title;
  final List<String> options;
  final int initialIndex;

  @override
  State<_RuleWheelDialog> createState() => _RuleWheelDialogState();
}

class _RuleWheelDialogState extends State<_RuleWheelDialog> {
  static const double _itemExtent = 40;

  late int _index;
  late final FixedExtentScrollController _controller;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = FixedExtentScrollController(initialItem: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: 264,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F1D2E), Color(0xFF080F19), Color(0xFF060C14)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: DuelColors.borderPanel),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: DuelColors.accent.withValues(alpha: 0.06),
              blurRadius: 18,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 3,
                  height: 14,
                  decoration: BoxDecoration(
                    color: DuelColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DuelType.sans(
                      14,
                      weight: FontWeight.w600,
                      color: DuelColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${_index + 1}/${widget.options.length}',
                  style: DuelType.sans(11, color: DuelColors.textGhost),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: _itemExtent * 4.5,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 中间选中槽位
                  IgnorePointer(
                    child: Container(
                      height: _itemExtent,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            DuelColors.accent.withValues(alpha: 0.05),
                            DuelColors.accent.withValues(alpha: 0.16),
                            DuelColors.accent.withValues(alpha: 0.05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: DuelColors.accent.withValues(alpha: 0.5),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: DuelColors.accent.withValues(alpha: 0.12),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                    ),
                  ),
                  // 上下渐隐，避免截断文字生硬
                  ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0, 0.24, 0.76, 1],
                    ).createShader(rect),
                    child: CupertinoPicker(
                      key: ValueKey('rule-wheel-${widget.wheelKey}'),
                      itemExtent: _itemExtent,
                      scrollController: _controller,
                      selectionOverlay: const SizedBox.shrink(),
                      onSelectedItemChanged: (i) => setState(() => _index = i),
                      children: [
                        for (var i = 0; i < widget.options.length; i++)
                          Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 120),
                              style: DuelType.sans(
                                i == _index ? 19 : 15,
                                weight: i == _index
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: i == _index
                                    ? DuelColors.accent
                                    : DuelColors.textMuted,
                              ),
                              child: Text(
                                widget.options[i],
                                key: ValueKey(
                                  'rule-wheel-${widget.wheelKey}-$i',
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _wheelButton(
                    label: '取消',
                    onTap: () => Navigator.pop(context),
                    primary: false,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _wheelButton(
                    label: '确定',
                    onTap: () => Navigator.pop(context, _index),
                    primary: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _wheelButton({
    required String label,
    required VoidCallback onTap,
    required bool primary,
  }) {
    final radius = BorderRadius.circular(10);
    return DuelHit(
      onTap: onTap,
      borderRadius: radius,
      hoverColor: primary
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.white.withValues(alpha: 0.05),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? DuelColors.accent : const Color(0xFF0A121C),
          borderRadius: radius,
          border: Border.all(
            color: primary ? DuelColors.accent : DuelColors.border,
          ),
        ),
        child: Text(
          label,
          style: DuelType.sans(
            13,
            weight: primary ? FontWeight.w700 : FontWeight.w500,
            color: primary ? DuelColors.inkOnAccent : DuelColors.textBody,
          ),
        ),
      ),
    );
  }
}
