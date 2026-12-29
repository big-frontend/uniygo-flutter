import 'dart:math' as math;

/// One-turn training puzzle. These effects are local to the preview.
enum RideCard {
  falcon(0, '疾风猎隼', '机械族 · 调整', '从手牌丢弃这张卡，获得 2 个高速指示物。', 3, 1200, 800),
  knight(
    1,
    '赤焰骑士',
    '战士族 · 效果',
    '与场上的「疾风猎隼」一起作为素材，从额外卡组同调召唤「天穹脉冲龙」。',
    4,
    1800,
    1200,
  ),
  boost(2, '超速回路', '高速魔法', '移除 4 个高速指示物。本回合战斗时，我方每只怪兽的攻击力上升 600。', 0, 0, 0),
  repair(
    3,
    '扳手机兵',
    '机械族 · 效果',
    '从手牌丢弃这张卡，回复 500 LP，并获得 1 个高速指示物。',
    2,
    500,
    900,
  ),
  panther(4, '夜影猎豹', '兽族 · 效果', '我方有至少 4 个高速指示物时，可从手牌特殊召唤这张卡。', 4, 1600, 1000),
  dragon(
    5,
    '天穹脉冲龙',
    '龙族 · 同调',
    '疾风猎隼 ＋ 赤焰骑士',
    7,
    2600,
    2100,
    summonArt: 'dragon',
  );

  const RideCard(
    this.art,
    this.title,
    this.type,
    this.effect,
    this.level,
    this.atk,
    this.def, {
    this.summonArt,
  });

  final int art;
  final String title;
  final String type;
  final String effect;
  final int level;
  final int atk;
  final int def;
  final String? summonArt;

  RideCard? get summonTarget => switch (this) {
    knight => dragon,
    panther => panther,
    _ => null,
  };

  String get action => switch (this) {
    knight => '同调召唤',
    boost => '发动魔法',
    panther => '特殊召唤',
    _ => '发动效果',
  };
}

enum RidePhase { main, battle, result }

enum Pile {
  grave('墓地'),
  extra('额外'),
  banished('除外');

  const Pile(this.title);
  final String title;
}

typedef StackId = ({bool rival, Pile pile});

/// Slots are in screen order for both riders. A null pile entry carries
/// no card identity, even when the user inspects it.
class RiderField {
  RiderField({required this.rival, required bool full}) {
    if (!full) {
      if (!rival) monsters[2] = RideCard.falcon;
      if (rival) {
        grave.addAll([RideCard.falcon, RideCard.repair, RideCard.boost]);
      }
      extra.add(rival ? null : RideCard.dragon);
      return;
    }
    monsters.setAll(
      0,
      rival
          ? [
              RideCard.falcon,
              RideCard.knight,
              RideCard.panther,
              RideCard.repair,
              RideCard.falcon,
            ]
          : [
              RideCard.repair,
              RideCard.panther,
              RideCard.dragon,
              RideCard.knight,
              RideCard.falcon,
            ],
    );
    guards.addAll(rival ? [3, 4] : [0, 4]);
    sets.addAll([0, 1, 2, 3, 4]);
    // Repeated illustrations are intentional in the dense layout fixture.
    grave.addAll(
      List.generate(rival ? 9 : 18, (i) => RideCard.values[(17 - i) % 5]),
    );
    extra.addAll(List.filled(rival ? 15 : 14, rival ? null : RideCard.dragon));
    banished.addAll(
      rival
          ? [
              RideCard.falcon,
              null,
              RideCard.panther,
              null,
              RideCard.knight,
              RideCard.falcon,
            ]
          : [
              RideCard.repair,
              RideCard.falcon,
              RideCard.boost,
              RideCard.panther,
            ],
    );
  }
  final bool rival;
  final monsters = List<RideCard?>.filled(5, null);
  final guards = <int>{};
  final sets = <int>{};
  final grave = <RideCard>[];
  final extra = <RideCard?>[];
  final banished = <RideCard?>[];

  List<RideCard?> cards(Pile pile) => switch (pile) {
    Pile.grave => grave,
    Pile.extra => extra,
    Pile.banished => banished,
  };

  void destroy(int column) {
    grave.add(monsters[column]!);
    monsters[column] = null;
    guards.remove(column);
  }
}

class RidingScenario {
  RidingScenario({this.full = false})
    : me = RiderField(rival: false, full: full),
      opponent = RiderField(rival: true, full: full) {
    if (full) {
      _hand.remove(RideCard.knight);
      _log.addAll(['双方怪兽区、魔陷区已满。', '天穹脉冲龙与赤焰骑士进入赛道。']);
    } else {
      _log.add('疾风猎隼已在场上，对方场上没有怪兽。');
    }
  }
  final bool full;
  final RiderField me, opponent;
  RiderField side(bool rival) => rival ? opponent : me;
  final _hand = [
    RideCard.falcon,
    RideCard.boost,
    RideCard.knight,
    RideCard.repair,
    RideCard.panther,
  ];
  final _log = ['第 5 回合 · 我方主要阶段 1'];
  final _attacked = <int>{};
  List<RideCard> get hand => List.unmodifiable(_hand);
  List<RideCard> get field => me.monsters.nonNulls.toList(growable: false);
  List<RideCard> get grave => List.unmodifiable(me.grave);
  List<String> get log => List.unmodifiable(_log);
  bool get won => rivalLife == 0;
  int damageDealt = 0;

  RidePhase _phase = RidePhase.main;
  RidePhase get phase => _phase;
  int _spc = 5;
  int get spc => _spc;
  int _life = 3200;
  int get life => _life;
  int _rivalLife = 2800;
  int get rivalLife => _rivalLife;
  int _bonus = 0;
  int get bonus => _bonus;
  int get speed =>
      146 + (field.contains(RideCard.dragon) ? 26 : 0) + (_bonus > 0 ? 18 : 0);
  int get attack => field.fold(0, (total, card) => total + card.atk + bonus);

  String? blockedReason(RideCard card) {
    if (_phase != RidePhase.main || !_hand.contains(card)) return '无法使用';
    return switch (card) {
      RideCard.panther when !me.monsters.contains(null) => '怪兽区已满',
      RideCard.boost when me.sets.length == 5 => '魔陷区已满',
      RideCard.panther || RideCard.boost when _spc < 4 => '需要 4 SPC',
      RideCard.knight when !field.contains(RideCard.falcon) => '缺少调整怪兽',
      _ => null,
    };
  }

  bool play(RideCard card) {
    if (blockedReason(card) != null) return false;
    _hand.remove(card);
    if (card.summonTarget != card) me.grave.add(card);
    switch (card) {
      case RideCard.knight:
        me.monsters[me.monsters.indexOf(RideCard.falcon)] = RideCard.dragon;
        me.extra.remove(RideCard.dragon);
        me.grave.add(RideCard.falcon);
        _log.add('疾风猎隼 ＋ 赤焰骑士 → 同调召唤天穹脉冲龙。');
      case RideCard.boost:
        _spc -= 4;
        _bonus += 600;
        _log.add('发动超速回路，消耗 4 SPC，全场我方怪兽 ATK +600。');
      case RideCard.panther:
        final slot = [2, 1, 3, 0, 4].firstWhere((i) => me.monsters[i] == null);
        me.monsters[slot] = card;
        _log.add('特殊召唤夜影猎豹。');
      case RideCard.repair:
        _life += 500;
        _spc++;
        _log.add('丢弃扳手机兵，回复 500 LP，获得 1 SPC。');
      case RideCard.falcon:
        _spc += 2;
        _log.add('丢弃手牌中的疾风猎隼，获得 2 SPC。');
      case RideCard.dragon:
        throw StateError('同调怪兽不能从手牌打出');
    }

    return true;
  }

  // All friendly set cards in this fixture are copies of the speed spell.
  bool activateSet(int column) {
    if (_phase != RidePhase.main || _spc < 4 || !me.sets.remove(column)) {
      return false;
    }
    me.grave.add(RideCard.boost);
    _spc -= 4;
    _bonus += 600;
    _log.add('翻开第 ${column + 1} 列超速回路，我方怪兽 ATK +600。');
    return true;
  }

  bool canStrike(int i) =>
      full &&
      phase == RidePhase.battle &&
      i >= 0 &&
      i < 5 &&
      me.monsters[i] != null &&
      !me.guards.contains(i) &&
      !_attacked.contains(i);
  Iterable<int> get attackers => Iterable<int>.generate(5).where(canStrike);
  bool canTarget(int i) => i >= 0 && i < 5 && opponent.monsters[i] != null;
  int margin(int from, int to) {
    final target = opponent.monsters[to]!;
    return me.monsters[from]!.atk +
        bonus -
        (opponent.guards.contains(to) ? target.def : target.atk);
  }

  bool strike(int from, int to) {
    if (!canStrike(from) || !canTarget(to)) return false;
    final delta = margin(from, to);
    final defending = opponent.guards.contains(to);
    final attacker = me.monsters[from]!, target = opponent.monsters[to]!;
    _attacked.add(from);
    if (delta > 0 || delta == 0 && !defending) opponent.destroy(to);
    if (delta <= 0 && !defending) me.destroy(from);
    final damage = defending ? 0 : math.max(0, delta);
    _rivalLife = math.max(0, _rivalLife - damage);
    _life = math.max(0, _life + math.min(0, delta));
    damageDealt += damage;
    _log.add(
      '${attacker.title} → ${target.title}，${delta < 0
          ? "我方 LP $delta"
          : damage > 0
          ? "对方 LP −$damage"
          : "无战斗伤害"}。',
    );
    if (won || life == 0 || attackers.isEmpty) _phase = RidePhase.result;
    return true;
  }

  void enterBattle() {
    if (_phase != RidePhase.main) return;
    _phase = RidePhase.battle;
    _log.add('进入战斗阶段。');
  }

  void attackAll() {
    if (full || _phase != RidePhase.battle) return;
    damageDealt = attack;
    _phase = RidePhase.result;
    _rivalLife = math.max(0, _rivalLife - attack);
    _log.add('全员直接攻击，合计伤害 $attack，对方剩余 $_rivalLife LP。');
  }
}
