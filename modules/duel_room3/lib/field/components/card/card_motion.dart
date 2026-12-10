import 'dart:math' as math;

import 'package:flame_3d/core.dart';

import '../../models/field_layout.dart';
import '../../util/tween_3d.dart';
import 'card_component.dart';
import 'card_state.dart';

/// 单张场上卡的运动状态：位置 / 旋转 / 缩放 / 登场 / 离场 / 攻击 / 受击。
///
/// 只负责视觉补间，不改对局事实；由 [ZoneGridComponent] 持有并统一 tick。
class CardMotion {
  CardMotion({
    required this.slot,
    required this.card,
    required int cardPosition,
    required this.faceOpponent,
    required this.engine,
  }) : _cardPosition = cardPosition,
       _yawAngle = Field3DLayout.orientedCardYaw(
         cardPosition,
         isMonsterZone: Field3DLayout.isMonsterRole(slot.role),
         faceOpponent: faceOpponent,
       );

  final ZoneSlot3D slot;
  final CardComponent card;
  final bool faceOpponent;
  final TweenEngine3D engine;

  int _cardPosition;
  double _yawAngle;
  double _flipSquash = 1;

  bool dying = false;
  bool exiting = false;

  /// 离场演出开始后经过的秒数（[die] / [playExit] 启动时归零）。
  ///
  /// 由 `ZoneGridComponent` 每帧累加：补间本身会自己收尾，这个计时只是
  /// 给「补间被覆盖 / 引擎被清 / 热重载打断」留一个兜底期限，免得卡永远
  /// 停在场上（实机表现为素材送墓后残影不消失）。
  double exitAge = 0;

  double get _targetYaw => Field3DLayout.orientedCardYaw(
    _cardPosition,
    isMonsterZone: Field3DLayout.isMonsterRole(slot.role),
    faceOpponent: faceOpponent,
  );

  void _compose() {
    card.rotation.setFrom(Quaternion.euler(_yawAngle, 0, 0));
  }

  void place() {
    card.position.setFrom(Field3DLayout.cardCenter(slot));
    _compose();
  }

  /// 表示形式变化：补间 yaw。
  void updatePose(int cardPosition) {
    if (cardPosition == _cardPosition) return;
    _cardPosition = cardPosition;
    final target = _targetYaw;
    if ((target - _yawAngle).abs() <= 1e-3) return;
    final from = _yawAngle;
    _yawAngle = target;
    engine.addScalar(
      ScalarTween(
        from: from,
        to: target,
        duration: 0.35,
        apply: (v) {
          _yawAngle = v;
          _compose();
        },
      ),
    );
  }

  void playEntrance(CardEntrance entrance) {
    switch (entrance) {
      case CardEntrance.flip:
        card.scale.setFrom(Vector3.all(1));
        engine.addScalar(
          ScalarTween(
            from: 1,
            to: 0.02,
            duration: 0.18,
            ease: easeInOutCubic,
            apply: (v) => card.scale.setFrom(Vector3(1, 1, v)),
            onComplete: () {
              card.setFace(code: card.code, faceDown: false);
              engine.addScalar(
                ScalarTween(
                  from: 0.02,
                  to: 1,
                  duration: 0.18,
                  ease: easeInOutCubic,
                  apply: (v) => card.scale.setFrom(Vector3(1, 1, v)),
                ),
              );
            },
          ),
        );
      case CardEntrance.summon:
        card.scale.setFrom(Vector3.all(0.01));
        engine.addVector(
          Vector3Tween(
            from: Vector3.all(0.01),
            to: Vector3.all(1),
            duration: 0.45,
            ease: easeOutBack,
            apply: (v) => card.scale.setFrom(v),
          ),
        );
      case CardEntrance.set:
      case CardEntrance.appear:
        card.scale.setFrom(Vector3.all(0.01));
        engine.addVector(
          Vector3Tween(
            from: Vector3.all(0.01),
            to: Vector3.all(1),
            duration: 0.3,
            ease: easeOutCubic,
            apply: (v) => card.scale.setFrom(v),
          ),
        );
    }
  }

  void lunge(Vector3 target, {void Function()? onImpact}) {
    final from = card.position.clone();
    final hit = from + (target - from) * 0.72;
    engine.addVector(
      Vector3Tween(
        from: from,
        to: hit,
        duration: 0.18,
        arcHeight: 0.28,
        ease: easeInCubic,
        apply: (v) => card.position.setFrom(v),
        onComplete: () {
          onImpact?.call();
          engine.addVector(
            Vector3Tween(
              from: hit,
              to: from,
              duration: 0.22,
              arcHeight: 0.12,
              ease: easeOutCubic,
              apply: (v) => card.position.setFrom(v),
            ),
          );
        },
      ),
    );
  }

  void shove(Vector3 awayDir, {double distance = 0.30}) {
    if (dying || exiting) return;
    final dir = Vector3(awayDir.x, 0, awayDir.z);
    if (dir.length < 1e-4) return;
    dir.normalize();
    final base = card.position.clone();
    engine.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: 0.22,
        apply: (t) {
          card.position.setFrom(
            base + dir * (math.sin(math.pi * t) * distance),
          );
        },
        onComplete: () => card.position.setFrom(base),
      ),
    );
  }

  void die({void Function()? onDone}) {
    dying = true;
    exitAge = 0;
    final fromY = card.position.y;
    engine.addVector(
      Vector3Tween(
        from: card.position.clone(),
        to: card.position.clone()..y = fromY + 0.16,
        duration: 0.45,
        ease: easeOutCubic,
        apply: (v) => card.position.setFrom(v),
        onComplete: onDone,
      ),
    );
    engine.addVector(
      Vector3Tween(
        from: card.scale.clone(),
        to: Vector3.all(0.01),
        duration: 0.45,
        ease: easeOutCubic,
        apply: (v) => card.scale.setFrom(v),
      ),
    );
  }

  void playExit(CardExit exit, Vector3 target, {void Function()? onDone}) {
    if (exiting || dying) return;
    exiting = true;
    exitAge = 0;
    final from = card.position.clone();
    final fromScale = card.scale.clone();

    void move({
      required double duration,
      double arcHeight = 0,
      required EaseFn ease,
      required double endScale,
    }) {
      engine.addVector(
        Vector3Tween(
          from: from,
          to: target,
          duration: duration,
          arcHeight: arcHeight,
          ease: ease,
          apply: (v) => card.position.setFrom(v),
        ),
      );
      engine.addVector(
        Vector3Tween(
          from: fromScale,
          to: Vector3.all(endScale),
          duration: duration,
          ease: ease,
          apply: (v) =>
              card.scale.setFrom(Vector3(v.x, v.y, v.z * _flipSquash)),
          onComplete: onDone,
        ),
      );
    }

    void flipToBack(double half) {
      engine.addScalar(
        ScalarTween(
          from: 1,
          to: 0,
          duration: half,
          ease: easeInOutCubic,
          apply: (v) => _flipSquash = v,
          onComplete: () {
            card.setFace(code: card.code, faceDown: true);
            engine.addScalar(
              ScalarTween(
                from: 0,
                to: 1,
                duration: half,
                ease: easeInOutCubic,
                apply: (v) => _flipSquash = v,
              ),
            );
          },
        ),
      );
    }

    switch (exit) {
      case CardExit.grave:
        move(
          duration: 0.24,
          arcHeight: 120 / Field3DLayout.designPxPerUnit,
          ease: easeOutCubic,
          endScale: 0.60,
        );
      case CardExit.deck:
        move(duration: 0.26, ease: easeInCubic, endScale: 0.55);
        flipToBack(0.13);
      case CardExit.extra:
        move(duration: 0.26, ease: easeInCubic, endScale: 0.62);
        flipToBack(0.13);
    }
  }
}
