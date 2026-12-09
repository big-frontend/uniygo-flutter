import '../../util/field_zone_key.dart';

/// 场上的一张卡（含身份、位置、表示形式与数值；
/// 卡槽定位见 [zoneKeyOf]）。
class FieldCard {
  final int code;
  final int controller;
  final int zone;
  final int sequence;
  final int position;
  final int overlayCount;
  final bool disabled;
  final int? attack;
  final int? defense;
  final String? name;

  /// 卡上指示物：counterType -> 数量。空表示没有指示物。
  ///
  /// 数据来源：MSG_UPDATE_DATA 的 `MsgUpdateAction.counters`（权威快照），
  /// 以及 MSG_ADD_COUNTER / MSG_REMOVE_COUNTER 的增量。
  final Map<int, int> counters;

  const FieldCard({
    required this.code,
    required this.controller,
    required this.zone,
    required this.sequence,
    this.position = 0,
    this.overlayCount = 0,
    this.disabled = false,
    this.attack,
    this.defense,
    this.name,
    this.counters = const {},
  });

  /// 卡槽标识（`controller_zone_sequence`，见 [zoneKeyOf]）。
  String get zoneKey => zoneKeyOf(controller, zone, sequence);

  /// 指示物增量（负数为移除，归零移除 key）。
  FieldCard withCounter(int counterType, int delta) {
    final next = Map<int, int>.from(counters);
    final count = (next[counterType] ?? 0) + delta;
    if (count > 0) {
      next[counterType] = count;
    } else {
      next.remove(counterType);
    }
    return copyWith(counters: next);
  }

  FieldCard copyWith({
    int? code,
    int? controller,
    int? zone,
    int? sequence,
    int? position,
    int? overlayCount,
    bool? disabled,
    Object? attack = _undefined,
    Object? defense = _undefined,
    Object? name = _undefined,
    Map<int, int>? counters,
  }) {
    return FieldCard(
      code: code ?? this.code,
      controller: controller ?? this.controller,
      zone: zone ?? this.zone,
      sequence: sequence ?? this.sequence,
      position: position ?? this.position,
      overlayCount: overlayCount ?? this.overlayCount,
      disabled: disabled ?? this.disabled,
      attack: identical(attack, _undefined) ? this.attack : attack as int?,
      defense: identical(defense, _undefined) ? this.defense : defense as int?,
      name: identical(name, _undefined) ? this.name : name as String?,
      counters: counters ?? this.counters,
    );
  }
}

const Object _undefined = Object();
