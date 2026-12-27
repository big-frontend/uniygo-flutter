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
  // 按叠放序号保存公开卡码，未知为 0。重连时可能仅有数量。
  final List<int> overlayCodes;
  List<int> get materials => List.generate(
    overlayCount,
    (i) => i < overlayCodes.length ? overlayCodes[i] : 0,
  );
  final bool disabled;
  final int? level;
  final int? attack;
  final int? defense;
  final String? name;

  /// 超量阶级（XYZ 怪兽；非超量为 null/0）。
  final int? rank;

  /// 连接值（Link 怪兽；非连接为 null/0）。
  final int? link;

  /// 灵摆刻度（左/右；非灵摆为 null/0）。
  final int? lscale;
  final int? rscale;

  /// 基础攻守（未被效果修正的原始值）；与当前 [attack]/[defense] 对比，
  /// 展示层据此提示上升/下降。
  final int? baseAttack;
  final int? baseDefense;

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
    this.overlayCodes = const [],
    this.disabled = false,
    this.level,
    this.attack,
    this.defense,
    this.name,
    this.rank,
    this.link,
    this.lscale,
    this.rscale,
    this.baseAttack,
    this.baseDefense,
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
    List<int>? overlayCodes,
    bool? disabled,
    Object? level = _undefined,
    int? attack,
    int? defense,
    Object? name = _undefined,
    int? rank,
    int? link,
    int? lscale,
    int? rscale,
    int? baseAttack,
    int? baseDefense,
    Map<int, int>? counters,
  }) {
    return FieldCard(
      code: code ?? this.code,
      controller: controller ?? this.controller,
      zone: zone ?? this.zone,
      sequence: sequence ?? this.sequence,
      position: position ?? this.position,
      overlayCount: overlayCount ?? this.overlayCount,
      overlayCodes: overlayCodes ?? this.overlayCodes,
      disabled: disabled ?? this.disabled,
      level: identical(level, _undefined) ? this.level : level as int?,
      attack: attack ?? this.attack,
      defense: defense ?? this.defense,
      name: identical(name, _undefined) ? this.name : name as String?,
      rank: rank ?? this.rank,
      link: link ?? this.link,
      lscale: lscale ?? this.lscale,
      rscale: rscale ?? this.rscale,
      baseAttack: baseAttack ?? this.baseAttack,
      baseDefense: baseDefense ?? this.baseDefense,
      counters: counters ?? this.counters,
    );
  }
}

const Object _undefined = Object();
