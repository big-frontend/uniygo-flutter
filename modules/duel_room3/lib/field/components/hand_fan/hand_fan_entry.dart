import '../card/card_component.dart';

/// 一张手牌的稳定身份与当前卡号；卡体是独立的 [CardComponent]。
class HandFanEntry {
  HandFanEntry({required this.id, required this.code, required bool faceDown})
    : card = CardComponent(code: code, faceDown: faceDown, upright: true);

  final int id;
  int code;
  final CardComponent card;
}
