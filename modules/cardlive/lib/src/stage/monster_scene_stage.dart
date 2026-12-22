import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_scene/scene.dart' as scene;
import 'package:resource_model/resource_model.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../nodes/effects/summon_arrival_node.dart';
import '../nodes/judges/concert_judges_node.dart';
import '../nodes/stage_actor_node.dart';
import '../nodes/venue/concert_venue_node.dart';
import '../themes/stage_style.dart';
import '../util/model_bounds.dart';
import 'stage_camera_geometry.dart';
import 'stage_controller.dart';
import 'stage_venue_layout.dart';
import 'summon/stage_entrance.dart';

/// 多个怪兽共用一个 Scene；成员变动不会重建相机、引擎或已有模型。
class MonsterSceneStage extends StatefulWidget {
  const MonsterSceneStage({
    super.key,
    required this.controller,
    this.onSummon,
    this.onRoar,
    this.onCue,
  });
  final StageController controller;
  final ValueChanged<int>? onSummon;
  final VoidCallback? onRoar;
  final ValueChanged<EntranceSound>? onCue;

  @override
  State<MonsterSceneStage> createState() => _MonsterSceneStageState();
}

class _MonsterSceneStageState extends State<MonsterSceneStage> {
  scene.Scene? _scene;
  ConcertVenueNode? _venue;
  ConcertJudgesNode? _judges;
  Object? _error;
  final Map<int, StageActorNode> _nodes = {};
  final Set<int> _pending = {};
  final Map<String, Future<scene.Node>> _templates = {};
  double _yaw = StageVenueLayout.initialYaw;
  double _zoom = 1;
  double _pitch = StageVenueLayout.initialPitch;
  scene.PerspectiveCamera? _lastCamera;
  Size _viewSize = Size.zero;
  StageActorNode? _cameraActor;
  double _focusMix = 0;
  vm.Aabb3? _focusBounds;
  vm.Vector3 _focusPoint = vm.Vector3(0, 1.25, 0);

  StageActorNode? _actorForNode(scene.Node? hit) {
    while (hit != null) {
      for (final actor in _nodes.values) {
        if (identical(actor, hit) && actor.exitAge == null) return actor;
      }
      hit = hit.parent;
    }
    return null;
  }

  StageActorNode? _pickActor(Offset at) {
    final camera = _lastCamera;
    if (camera == null || _viewSize.isEmpty) return null;
    final hit = _scene?.raycast(
      camera.screenPointToRay(at, _viewSize),
      where: (node) => _actorForNode(node) != null,
    );
    return _actorForNode(hit?.node);
  }

  void _focusActor(StageActorNode actor) {
    _zoom = 1;
    if (widget.controller.focusedId == actor.actor.id) return;
    _yaw = 0;
    _pitch = 0.15;
    widget.controller.focus(actor.actor.id);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncActors);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      await scene.Scene.initializeStaticResources();
      if (!mounted) return;
      final stage = scene.Scene()..environmentIntensity = 1.15;
      final venue = ConcertVenueNode();
      final judges = await ConcertJudgesNode.create();
      if (!mounted) return;
      venue.add(judges);
      _judges = judges;
      stage.add(venue);
      _venue = venue;
      setState(() {
        _scene = stage;
        _error = null;
      });
      _syncActors();
    } catch (error, stack) {
      debugPrint('CardLive stage initialization: $error\n$stack');
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void didUpdateWidget(MonsterSceneStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncActors);
      widget.controller.addListener(_syncActors);
      _syncActors();
    }
  }

  void _syncActors() {
    if (_scene == null) return;
    final actors = widget.controller.actors;
    final cameraActor = _cameraActor;
    if (cameraActor != null &&
        widget.controller.selectedId != cameraActor.actor.id) {
      _cameraActor = null;
    }
    final ids = actors.map((a) => a.id).toSet();
    for (final node in _nodes.values) {
      if (!ids.contains(node.actor.id)) node.exitAge ??= 0;
    }
    for (final actor in actors) {
      if (!_nodes.containsKey(actor.id) &&
          !_pending.contains(actor.id) &&
          actor.status == StageActorStatus.loading) {
        _pending.add(actor.id);
        unawaited(_loadActor(actor));
      }
    }
    for (var i = 0; i < actors.length; i++) {
      final node = _nodes[actors[i].id];
      if (node == null) continue;
      node.destination = StageVenueLayout.slotPosition(actors[i].slot);
      final accent = actors[i].monster.accent;
      final selected = widget.controller.selectedId == actors[i].id;
      node.setHalo(accent: accent, selected: selected);
    }
  }

  Future<scene.Node> _template(String asset) {
    final cached = _templates[asset];
    if (cached != null) return cached;
    final future = scene.Node.fromGlbAsset(
      'packages/resource_model/assets/$asset',
    );
    _templates[asset] = future;
    // 失败不缓存，成员可重试。
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object e) {
          _templates.remove(asset);
        },
      ),
    );
    return future;
  }

  Future<void> _loadActor(StageActor actor) async {
    try {
      final asset = ResourceModel.getModelAssetByPassword(actor.monster.code);
      if (asset == null) throw StateError('该怪兽尚未配置模型');
      final template = await _template(asset);
      if (!mounted || !widget.controller.contains(actor)) return;
      final node = StageActorNode.fromTemplate(actor, template);
      _nodes[actor.id] = node;
      _scene!.add(node);
      widget.controller.markReady(actor);
      _syncActors();
      if (!widget.controller.contains(actor)) return;
      final entry = _nodes[actor.id]!;
      entry.position.setFrom(entry.destination);
      final sequence = entry.entrance;
      if (sequence == null) {
        _arrival(entry);
      } else {
        entry.cameraEnd = sequence.duration + 1.15;
        sequence.effects.visible = false;
        _scene!.add(sequence.effects);
        if (widget.controller.selectedId == actor.id) _cameraActor = entry;
      }
    } catch (error, stack) {
      debugPrint('CardLive model ${actor.monster.code}: $error\n$stack');
      if (mounted) widget.controller.markFailed(actor, '模型加载失败，请重试');
    } finally {
      _pending.remove(actor.id);
    }
  }

  void _arrival(StageActorNode node) {
    final arrival = SummonArrivalNode(node.actor.monster.accent);
    node.arrival = arrival;
    _scene!.add(arrival);
    _judges?.react();
    widget.onSummon?.call(node.actor.id);
  }

  void _tick(Duration elapsed, double delta) {
    final dt = math.min(delta, 0.05);
    _venue?.tick(elapsed.inMicroseconds / 1e6, dt);
    _judges?.tick(dt);
    final focused = _nodes[widget.controller.focusedId];
    final focusing = focused != null && focused.exitAge == null;
    _focusMix += ((focusing ? 1 : 0) - _focusMix) * (1 - math.exp(-dt * 7));
    // 垂直环绕到舞台下方时，隐藏会遮挡英雄的舞台和脚下底座。
    final inspectBelow =
        _cameraActor == null &&
        focusing &&
        (_lastCamera?.position.y ?? 1) < 0.1;
    _venue?.visible = !inspectBelow;
    for (final node in _nodes.values) {
      for (final child in node.children) {
        if (!identical(child, node.model)) child.visible = !inspectBelow;
      }
    }
    final remove = <int>[];
    for (final node in _nodes.values) {
      final wasBusy = node.busy;
      final previousAge = node.age;
      final sequence = node.entrance;
      node.age += sequence == null ? dt : delta.clamp(0.0, .12);
      if (sequence != null) {
        bool crossed(double event) => previousAge < event && node.age >= event;
        if (node.exitAge == null) {
          if (crossed(sequence.arrivalTime)) _arrival(node);
          for (final (time, sound) in sequence.sounds) {
            if (crossed(time)) widget.onCue?.call(sound);
          }
          final roar = sequence.roarTime;
          if (roar != null && crossed(roar)) widget.onRoar?.call();
          node.shot = sequence.shot(
            node.age.clamp(0.0, sequence.duration),
            node.destination,
          );
        }
        if (node.age >= sequence.duration || node.exitAge != null) {
          _scene!.remove(sequence.effects);
          sequence.finish();
          node.entrance = null;
          node.clips['Idle']
            ?..weight = 1
            ..replay();
        }
      }
      final arrival = node.arrival;
      if (arrival != null) {
        arrival.tick(node.age - previousAge, node.position);
        if (arrival.done || node.exitAge != null) {
          _scene!.remove(arrival);
          node.arrival = null;
        }
      }
      node.tickMotion();
      if (wasBusy &&
          !node.busy &&
          node.actor.id == widget.controller.selectedId) {
        setState(() {});
      }
      final exiting = node.exitAge;
      if (exiting != null) node.exitAge = exiting + dt;
      if ((node.exitAge ?? 0) >= 0.35) {
        remove.add(node.actor.id);
        continue;
      }
      final t = (node.age / 0.65).clamp(0.0, 1.0);
      final enter = node.entrance == null
          ? Curves.easeOutCubic.transform(t)
          : 1.0;
      final exit = (1 - (node.exitAge ?? 0) / 0.35).clamp(0.001, 1.0);
      final scale = math.max(0.001, enter * exit);
      node.position +=
          (node.destination - node.position) * (1 - math.exp(-dt * 7));
      node.localTransform = vm.Matrix4.translationValues(
        node.position.x,
        (1 - enter) * 0.8 - (1 - exit) * 1.5,
        node.position.z,
      )..scaleByDouble(scale, scale, scale, 1);
      final entrance = node.entrance;
      if (entrance != null) {
        node.model.localTransform = entrance.transform(node.age, node.position);
        entrance.effects.visible = true;
        entrance.tickEffects(node.age, node.position);
      } else if (node.exitAge == null) {
        node.model.localTransform = vm.Matrix4.rotationY(math.pi);
      }
      if (_cameraActor == node && node.age >= node.cameraEnd) {
        _cameraActor = null;
      }
    }
    // 模型已完成本帧的位置/缩放更新，再取实际网格的世界包围盒。
    _focusBounds = focusing ? stageModelBounds(focused.model) : null;
    final bounds = _focusBounds;
    if (bounds != null) {
      _focusPoint += (bounds.center - _focusPoint) * (1 - math.exp(-dt * 9));
    }
    for (final id in remove) {
      _scene!.remove(_nodes.remove(id)!);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncActors);
    _scene?.removeAll();
    _nodes.clear();
    _templates.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.view_in_ar_outlined,
                color: StageStyle.gold,
                size: 44,
              ),
              const SizedBox(height: 16),
              const Text(
                '3D 舞台暂时无法启动',
                style: TextStyle(color: StageStyle.text, fontSize: 18),
              ),
              const SizedBox(height: 8),
              const Text(
                '舞台资源初始化失败，请重试或重新启动应用。',
                style: TextStyle(color: StageStyle.muted),
              ),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: _initialize, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    final stage = _scene;
    if (stage == null) {
      return const Center(
        child: CircularProgressIndicator(color: StageStyle.gold),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final aspect =
            constraints.maxWidth / math.max(1, constraints.maxHeight);
        _viewSize = Size(constraints.maxWidth, constraints.maxHeight);
        final target = _nodes[widget.controller.selectedId];
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: (event) {
                  if (event is! PointerScrollEvent ||
                      event.scrollDelta.dy == 0) {
                    return;
                  }
                  _cameraActor = null;
                  GestureBinding.instance.pointerSignalResolver.register(
                    event,
                    (_) {
                      setState(
                        () =>
                            _zoom = stageWheelZoom(_zoom, event.scrollDelta.dy),
                      );
                    },
                  );
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final actor = _pickActor(details.localPosition);
                    if (actor != null) setState(() => _focusActor(actor));
                  },
                  onScaleStart: (details) {
                    _cameraActor = null;
                    final actor = _pickActor(details.localFocalPoint);
                    if (actor != null &&
                        widget.controller.focusedId != actor.actor.id) {
                      _focusActor(actor);
                    }
                    _gestureZoom = _zoom;
                  },
                  onScaleUpdate: (details) {
                    setState(() {
                      if (details.pointerCount >= 2) {
                        _zoom = (_gestureZoom * details.scale).clamp(0.5, 2.2);
                      } else {
                        _yaw -= details.focalPointDelta.dx * 0.008;
                        _pitch += details.focalPointDelta.dy * 0.008;
                      }
                    });
                  },
                  child: scene.SceneView(
                    stage,
                    onTick: _tick,
                    cameraBuilder: (_) {
                      final distance =
                          stageFrameDistance(
                            StageVenueLayout.overviewBounds,
                            yaw: _yaw,
                            pitch: _pitch,
                            aspect: aspect,
                            target: StageVenueLayout.wideTarget,
                            margin: 1.04,
                          ) /
                          _zoom;
                      final wideTarget = StageVenueLayout.wideTarget;
                      var target =
                          wideTarget * (1 - _focusMix) +
                          _focusPoint * _focusMix;
                      final bounds = _focusBounds;
                      final closeDistance =
                          (bounds == null
                              ? 4.6 / math.min(1.0, aspect)
                              : stageFrameDistance(
                                  bounds,
                                  yaw: _yaw,
                                  pitch: _pitch,
                                  aspect: aspect,
                                  target: _focusPoint,
                                )) /
                          _zoom;
                      var radius =
                          distance * (1 - _focusMix) +
                          closeDistance * _focusMix;
                      var yaw = _yaw, pitch = _pitch;
                      final actor = _cameraActor;
                      final shot = actor?.shot;
                      if (actor != null && shot != null) {
                        final follow =
                            entranceEase(actor.age, 0, .58) -
                            entranceEase(
                              actor.age,
                              actor.cameraEnd - 1.15,
                              actor.cameraEnd,
                            );
                        target.addScaled(shot.target - target, follow);
                        final shotRadius =
                            shot.radius / math.min(1.0, math.max(.60, aspect));
                        radius += (shotRadius - radius) * follow;
                        yaw += (shot.yaw - yaw) * follow;
                        pitch += (shot.pitch - pitch) * follow;
                      }
                      final eye = target + stageOrbitOffset(yaw, pitch, radius);
                      _venue?.updateSightline(eye);
                      return _lastCamera = scene.PerspectiveCamera(
                        position: eye,
                        up: stageOrbitUp(yaw, pitch),
                        target: target,
                        fovRadiansY: 45 * math.pi / 180,
                        fovFar: math.max(100, distance * 4),
                      );
                    },
                  ),
                ),
              ),
            ),
            if (widget.controller.actors.isEmpty)
              const Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 42,
                          color: StageStyle.gold,
                        ),
                        SizedBox(height: 20),
                        Text(
                          '舞台，等你开场',
                          style: TextStyle(
                            color: StageStyle.text,
                            fontSize: 23,
                            letterSpacing: 2,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          '从卡库邀请第一位怪兽',
                          style: TextStyle(
                            color: StageStyle.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (target != null && target.clips.containsKey('Attack'))
              Positioned(
                top: 10,
                right: 16,
                child: Row(
                  children: [
                    if (target.clips.containsKey('Roar'))
                      _actionButton(target, Icons.graphic_eq, '咆哮', 'Roar'),
                    const SizedBox(width: 6),
                    _actionButton(target, Icons.bolt, '攻击', 'Attack'),
                  ],
                ),
              ),
            Positioned(
              right: 20,
              bottom: 16,
              child: Row(
                children: [
                  _cameraButton(Icons.remove, '拉远', () => _adjustZoom(1 / 1.2)),
                  _cameraButton(Icons.add, '拉近', () => _adjustZoom(1.2)),
                  _cameraButton(
                    Icons.center_focus_strong,
                    '复位镜头',
                    () => setState(() {
                      _cameraActor = null;
                      widget.controller.resetFocus();
                      _zoom = 1;
                      _yaw = StageVenueLayout.initialYaw;
                      _pitch = StageVenueLayout.initialPitch;
                    }),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _actionButton(
    StageActorNode target,
    IconData icon,
    String label,
    String clip,
  ) => FilledButton.tonalIcon(
    onPressed: target.busy
        ? null
        : () {
            if (!target.play(clip)) return;
            setState(() {});
            if (clip == 'Roar') widget.onRoar?.call();
          },
    style: FilledButton.styleFrom(
      backgroundColor: StageStyle.panel,
      foregroundColor: StageStyle.gold,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    icon: Icon(icon, size: 17),
    label: Text(label),
  );

  void _adjustZoom(double factor) => setState(() {
    _cameraActor = null;
    _zoom = (_zoom * factor).clamp(.5, 2.2);
  });

  double _gestureZoom = 1;
  Widget _cameraButton(IconData icon, String tooltip, VoidCallback onPressed) =>
      IconButton.filledTonal(
        onPressed: onPressed,
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: StageStyle.panel,
          foregroundColor: StageStyle.gold,
        ),
        icon: Icon(icon, size: 19),
      );
}
