import 'package:flutter/foundation.dart';

/// 房间规则值（建房/好友对战/人机/自由房间各页签共用）。
///
/// 纯数据模型：字段都是 UI 下拉的索引或开关；与协议层 RoomOptions 解耦，
/// 由各 launch 逻辑按需转换成协议字段。
@immutable
class RoomRuleConfig {
  const RoomRuleConfig({
    this.collapsed = false,
    this.mode = 0,
    this.env = 0,
    this.rule = 0,
    this.master = 5,
    int? lp,
    this.hand = 5,
    this.draw = 1,
    this.time = 300,
    this.banlist = 0,
    this.noCheck = false,
    this.noShuffle = false,
    this.autoDeath = false,
  }) : lp = lp ?? (mode == 2 ? 16000 : 8000);

  final bool collapsed;

  /// 赛制：0=单局 / 1=三局两胜 / 2=双打 2v2（与协议 RoomMode 顺序一致）。
  final int mode;

  /// 自由房间环境序号（0=Koishi / 1=mycard / 2=mercury233）。
  final int env;

  final int rule;
  final int master;
  final int lp;
  final int hand;
  final int draw;
  final int time;
  final int banlist;

  final bool noCheck;
  final bool noShuffle;
  final bool autoDeath;

  // ── 协议数值（编解码用）────────────────────────────────────────

  /// 大师规则协议值：1=大师规则1 / 2=大师规则2 / 3=大师规则3 /
  /// 4=新大师规则 / 5=大师规则2020。
  int get duelRuleValue => master.clamp(1, 5);

  /// 初始 LP（直接存数值）。
  int get startLpValue => lp;

  /// 初始手牌。
  int get startHandValue => hand;

  /// 每回合抽卡数。
  int get drawCountValue => draw;

  /// 每回合时限（60～999 秒），客户端不允许不限时。
  int get timeLimitValue => time;

  RoomRuleConfig copyWith({
    bool? collapsed,
    int? mode,
    int? env,
    int? rule,
    int? master,
    int? lp,
    int? hand,
    int? draw,
    int? time,
    int? banlist,
    bool? noCheck,
    bool? noShuffle,
    bool? autoDeath,
  }) {
    return RoomRuleConfig(
      collapsed: collapsed ?? this.collapsed,
      mode: mode ?? this.mode,
      env: env ?? this.env,
      rule: rule ?? this.rule,
      master: master ?? this.master,
      lp:
          lp ??
          (mode != null && this.lp == (this.mode == 2 ? 16000 : 8000)
              ? (mode == 2 ? 16000 : 8000)
              : this.lp),
      hand: hand ?? this.hand,
      draw: draw ?? this.draw,
      time: (time ?? this.time).clamp(60, 999),
      banlist: banlist ?? this.banlist,
      noCheck: noCheck ?? this.noCheck,
      noShuffle: noShuffle ?? this.noShuffle,
      autoDeath: autoDeath ?? this.autoDeath,
    );
  }

  /// 持久化用（不含 [collapsed] 这类纯 UI 状态）。
  Map<String, dynamic> toJson() => {
    'mode': mode,
    'env': env,
    'rule': rule,
    'master': master,
    'masterVersion': 2,
    'lp': lp,
    'hand': hand,
    'draw': draw,
    'time': time,
    'banlist': banlist,
    'noCheck': noCheck,
    'noShuffle': noShuffle,
    'autoDeath': autoDeath,
  };

  factory RoomRuleConfig.fromJson(Map<String, dynamic> json) {
    final env = (json['env'] ?? 0) as int;
    final hasLegacyKoishiNoBanlist = json.containsKey('koishiNoBanlist');
    final legacyKoishiNoBanlist = (json['koishiNoBanlist'] ?? false) as bool;
    // 旧版 master 存的是下拉下标：0=MR 2020、1=MR 2019、2=新大师规则；
    // 新版直接存协议值 1～5，用 masterVersion=2 区分。
    final rawMaster = json['master'] as int?;
    final master = json['masterVersion'] == 2
        ? (rawMaster ?? 5).clamp(1, 5)
        : switch (rawMaster) {
            1 || 2 => 4,
            _ => 5,
          };
    return RoomRuleConfig(
      mode: (json['mode'] ?? 0) as int,
      env: env,
      rule: (json['rule'] ?? 0) as int,
      master: master,
      lp: (json['lp'] ?? (json['mode'] == 2 ? 16000 : 8000)) as int,
      hand: (json['hand'] ?? 5) as int,
      draw: (json['draw'] ?? 1) as int,
      time: ((json['time'] ?? 300) as int).clamp(60, 999),
      // 旧版 Koishi 的独立「无禁限」开关迁移为统一 banlist 下标：
      // true → 无禁限(1)，false → 服务器默认(0)；不能沿用旧的 233 banlist。
      banlist: env == 0 && hasLegacyKoishiNoBanlist
          ? (legacyKoishiNoBanlist ? 1 : 0)
          : (json['banlist'] ?? 0) as int,
      noCheck: (json['noCheck'] ?? false) as bool,
      noShuffle: (json['noShuffle'] ?? false) as bool,
      autoDeath: (json['autoDeath'] ?? false) as bool,
    );
  }
}
