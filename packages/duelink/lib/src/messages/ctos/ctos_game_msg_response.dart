import 'dart:typed_data';
import '../../constants.dart';
import '../../model/card.dart';
import '../../model/hand_type.dart';
import '../../protocol/buffer_io.dart';

/// CTOS_RESPONSE (1)
///
/// 回复服务端的各种游戏内交互请求。
///
/// 一个 [CtosGameMsgResponse] 只包含一种响应类型的字段（互斥），
/// 编码时根据具体的响应类型构造对应的二进制数据：
///
/// - [selectIdleCmd]   → uint32: 选择的指令序号
/// - [selectPlace]     → controller(u8) + zone(u8) + sequence(u8)
/// - [selectMulti]     → count(u8) + [ptrs; count] (u8 each)
/// - [selectSingle]    → int32: 指针序号
/// - [selectEffectYn]  → uint32: 是否发动 (1=是, 0=否)
/// - [selectPosition]  → uint32: 表示形式
/// - [selectOption]    → uint32: 选项序号
/// - [selectBattleCmd] → uint32: 战斗指令
/// - [selectCounter]   → [int16; N]: 各计数器值
/// - [sortCard]        → [u8; N]: 排序索引
///
/// 参考 neos-ts 中 ctosGameMsgResponse/ 目录下的各响应类型定义。

class CtosSelectPlace {
  final int player;
  final int zone;
  final int sequence;

  const CtosSelectPlace({
    required this.player,
    required this.zone,
    required this.sequence,
  });

  /// 原始协议中的区域数字值。
  int get rawZone => zone;

  /// [rawZone] 的别名，便于与其他协议结构的 helper getter 保持一致。
  int get zoneCode => zone;

  /// 语义化的区域枚举，适合大多数消费场景。
  CardZone get zoneValue => zoneEnum;

  /// [zoneValue] 的别名，便于与其他协议结构保持一致。
  CardZone get zoneEnum => CardZone.of(zone);
}

class CtosGameMsgResponse {
  final int? selectIdleCmdCode;
  final List<CtosSelectPlace> places;
  CtosSelectPlace? get selectPlace => places.firstOrNull;
  final List<int>? selectMultiPtrs;
  final int? selectSinglePtr;
  final int? selectEffectYnResult;
  final int? selectPositionPos;
  final int? selectOptionCode;
  final int? selectBattleCmdValue;
  final List<int>? selectCounterValues;
  final List<int>? sortCardIndices;

  /// 局内猜拳（MSG_ROCK_PAPER_SCISSORS 响应）：1=剪刀 2=石头 3=布。
  final int? selectRpsHand;

  const CtosGameMsgResponse._({
    this.selectIdleCmdCode,
    this.places = const [],
    this.selectMultiPtrs,
    this.selectSinglePtr,
    this.selectEffectYnResult,
    this.selectPositionPos,
    this.selectOptionCode,
    this.selectBattleCmdValue,
    this.selectCounterValues,
    this.sortCardIndices,
    this.selectRpsHand,
  });

  /// 选择空闲阶段指令（MSG_SELECT_IDLE_CMD 响应）。
  factory CtosGameMsgResponse.selectIdleCmd(int code) =>
      CtosGameMsgResponse._(selectIdleCmdCode: code);
  /// 选择放置位置（MSG_SELECT_PLACE 响应）。
  factory CtosGameMsgResponse.selectPlace(CtosSelectPlace p) =>
      CtosGameMsgResponse.selectPlaces([p]);

  /// SELECT_PLACE / SELECT_DISFIELD use one consecutive triple per slot.
  factory CtosGameMsgResponse.selectPlaces(Iterable<CtosSelectPlace> slots) {
    final places = List<CtosSelectPlace>.unmodifiable(slots);
    if (places.isEmpty) throw ArgumentError.value(slots, 'slots');
    return CtosGameMsgResponse._(places: places);
  }
  /// 多选卡牌（MSG_SELECT_CARD / MSG_SELECT_TRIBUTE / MSG_SELECT_UNSELECT_CARD 响应）。
  factory CtosGameMsgResponse.selectMulti(List<int> ptrs) =>
      CtosGameMsgResponse._(selectMultiPtrs: ptrs);
  /// 单选卡牌（MSG_CONFIRM_CARDS 等多交互响应）。
  factory CtosGameMsgResponse.selectSingle(int ptr) =>
      CtosGameMsgResponse._(selectSinglePtr: ptr);
  /// 是否发动效果（MSG_SELECT_EFFECTYN 响应）。
  factory CtosGameMsgResponse.selectEffectYn(int result) =>
      CtosGameMsgResponse._(selectEffectYnResult: result);
  /// 选择表示形式（MSG_SELECT_POSITION 响应）。
  factory CtosGameMsgResponse.selectPosition(int pos) =>
      CtosGameMsgResponse._(selectPositionPos: pos);
  /// 选择选项（MSG_SELECT_OPTION 响应）。
  factory CtosGameMsgResponse.selectOption(int code) =>
      CtosGameMsgResponse._(selectOptionCode: code);
  /// 选择战斗指令（MSG_SELECT_BATTLE_CMD 响应）。
  factory CtosGameMsgResponse.selectBattleCmd(int cmd) =>
      CtosGameMsgResponse._(selectBattleCmdValue: cmd);
  /// 选择计数器（MSG_SELECT_COUNTER 响应）。
  factory CtosGameMsgResponse.selectCounter(List<int> values) =>
      CtosGameMsgResponse._(selectCounterValues: values);
  /// 排卡序（MSG_SORT_CARD 响应）。
  factory CtosGameMsgResponse.sortCard(List<int> indices) =>
      CtosGameMsgResponse._(sortCardIndices: indices);

  /// 局内猜拳（MSG_ROCK_PAPER_SCISSORS 响应，1 字节）。
  factory CtosGameMsgResponse.selectRps(HandType hand) =>
      CtosGameMsgResponse._(selectRpsHand: hand.value);

  int get protoId => CTOS_RESPONSE;

  /// 原始协议中的 position 数字值，仅在 `selectPosition` 变体下有意义。
  int? get rawPosition => selectPositionPos;

  /// [rawPosition] 的别名，便于与其他协议结构保持一致。
  int? get positionCode => selectPositionPos;

  /// 语义化的表示形式枚举。
  CardPosition? get cardPosition =>
      selectPositionPos == null ? null : CardPosition.of(selectPositionPos!);

  /// [cardPosition] 的别名，便于与其他 message 的 helper getter 保持一致。
  CardPosition? get positionValue =>
      cardPosition;

  /// 是否发动效果的语义化布尔值，仅在 `selectEffectYn` 变体下有意义。
  bool? get effectYnValue =>
      selectEffectYnResult == null ? null : selectEffectYnResult != 0;

  bool get isSelectIdleCmd => selectIdleCmdCode != null;

  bool get isSelectPlace => selectPlace != null;

  bool get isSelectMulti => selectMultiPtrs != null;

  bool get isSelectSingle => selectSinglePtr != null;

  bool get isSelectEffectYn => selectEffectYnResult != null;

  bool get isSelectPosition => selectPositionPos != null;

  bool get isSelectOption => selectOptionCode != null;

  bool get isSelectBattleCmd => selectBattleCmdValue != null;

  bool get isSelectCounter => selectCounterValues != null;

  bool get isSortCard => sortCardIndices != null;

  bool get isSelectRps => selectRpsHand != null;

  String get variantType {
    if (isSelectIdleCmd) return 'selectIdleCmd';
    if (isSelectPlace) return 'selectPlace';
    if (isSelectMulti) return 'selectMulti';
    if (isSelectSingle) return 'selectSingle';
    if (isSelectEffectYn) return 'selectEffectYn';
    if (isSelectPosition) return 'selectPosition';
    if (isSelectOption) return 'selectOption';
    if (isSelectBattleCmd) return 'selectBattleCmd';
    if (isSelectCounter) return 'selectCounter';
    if (isSortCard) return 'sortCard';
    if (isSelectRps) return 'selectRps';
    return 'unknown';
  }

  Uint8List encode() {
    final w = BufferWriter();
    if (selectIdleCmdCode != null) {
      w.writeUint32(selectIdleCmdCode!);
    } else if (selectPlace != null) {
      for (final place in places) {
        w.writeUint8(place.player);
        w.writeUint8(place.zone);
        w.writeUint8(place.sequence);
      }
    } else if (selectMultiPtrs != null) {
      w.writeUint8(selectMultiPtrs!.length);
      for (final p in selectMultiPtrs!) w.writeUint8(p);
    } else if (selectSinglePtr != null) {
      w.writeInt32(selectSinglePtr!);
    } else if (selectEffectYnResult != null) {
      w.writeUint32(selectEffectYnResult!);
    } else if (selectPositionPos != null) {
      w.writeUint32(selectPositionPos!);
    } else if (selectOptionCode != null) {
      w.writeUint32(selectOptionCode!);
    } else if (selectBattleCmdValue != null) {
      w.writeUint32(selectBattleCmdValue!);
    } else if (selectCounterValues != null) {
      for (final v in selectCounterValues!) w.writeInt16(v);
    } else if (sortCardIndices != null) {
      for (final i in sortCardIndices!) w.writeUint8(i);
    } else if (selectRpsHand != null) {
      w.writeUint8(selectRpsHand!);
    }
    return w.toBytes();
  }

  static CtosGameMsgResponse decode(Uint8List data) {
    if (data.length >= 4) {
      final r = BufferReader(data);
      return CtosGameMsgResponse._(selectSinglePtr: r.readInt32());
    }
    return CtosGameMsgResponse._();
  }

  @override
  String toString() => 'CtosGameMsgResponse($variantType)';
}
