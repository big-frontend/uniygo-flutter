import 'dart:ui';

/// 召唤动画鉴赏页的怪兽条目。
///
/// resource_model 按 [code] 加载 GLB，未配置模型时使用可换色的机械龙。
class LiveMonster {
  const LiveMonster({
    required this.id,
    required this.name,
    required this.code,
    required this.description,
    required this.accent,
    this.previewFov,
    this.metalColor,
    this.jointColor,
    this.glowColor,
  });

  /// 条目唯一标识（用于 widget key）。
  final String id;

  /// 怪兽名。
  final String name;

  /// 卡片密码（ocgcore card code）。
  final int code;

  /// 一句话介绍。
  final String description;

  /// 列表 UI 强调色。
  final Color accent;

  /// 鉴赏舞台的垂直视场角（度）。
  final double? previewFov;

  /// rig 换色（null 时用电子龙默认配色）。
  final Color? metalColor;
  final Color? jointColor;
  final Color? glowColor;
}

/// 鉴赏页怪兽列表。
const List<LiveMonster> monsterCatalog = [
  LiveMonster(
    id: 'cyber-dragon',
    name: '电子龙',
    code: 70095154,
    description: '银白机械龙身盘绕，赤红能源核心沿节甲排列',
    accent: Color(0xFF35E8FF),
  ),
  LiveMonster(
    id: 'elemental-hero-neos',
    name: '元素英雄 新宇侠',
    code: 89943723,
    description: '银白战甲，胸前闪耀新宇之光',
    accent: Color(0xFF7CC8FF),
    previewFov: 21,
  ),
  LiveMonster(
    id: 'elemental-hero-wildheart',
    name: '元素英雄 荒野侠',
    code: 86188410,
    description: '肩负巨刃，赤色战纹环绕双臂',
    accent: Color(0xFFE4AD6C),
    previewFov: 22,
  ),
  LiveMonster(
    id: 'elemental-hero-bladedge',
    name: '元素英雄 金刃侠',
    code: 59793705,
    description: '黄金重甲，双臂与背部展开利刃',
    accent: Color(0xFFFFCE64),
    previewFov: 24,
  ),
  LiveMonster(
    id: 'elemental-hero-sparkman',
    name: '元素英雄 电光人',
    code: 20721928,
    description: '身披蓝金战甲，举起闪电枪发射雷电',
    accent: Color(0xFF54F5FF),
    previewFov: 21,
  ),
  LiveMonster(
    id: 'elemental-hero-clayman',
    name: '元素英雄 黏土侠',
    code: 84327329,
    description: '厚重岩甲，挺身守护同伴',
    accent: Color(0xFFE5C479),
    previewFov: 23,
  ),
  LiveMonster(
    id: 'elemental-hero-bubbleman',
    name: '元素英雄 水泡侠',
    code: 79979666,
    description: '银蓝披风，水泡炮出击',
    accent: Color(0xFF75CBFF),
    previewFov: 23,
  ),
  LiveMonster(
    id: 'elemental-hero-avian',
    name: '元素英雄 羽翼侠',
    code: 21844576,
    description: '翠羽白翼，从天际俯冲',
    accent: Color(0xFF71EDAD),
    previewFov: 23,
  ),
  LiveMonster(
    id: 'elemental-hero-burstinatrix',
    name: '元素英雄 爆热女郎',
    code: 58932615,
    description: '金冠赤甲，掌中燃起烈火',
    accent: Color(0xFFFF794E),
    previewFov: 22,
  ),
  LiveMonster(
    id: 'blue-eyes-white-dragon',
    name: '青眼白龙',
    code: 89631139,
    description: '银蓝鳞甲，弯颈展翼',
    accent: Color(0xFF82C8FF),
  ),
  LiveMonster(
    id: 'dark-magician',
    name: '黑魔导',
    code: 46986414,
    description: '黑魔术师 · 紫晶重甲，横握翡翠长杖',
    accent: Color(0xFFD06BFF),
  ),
  LiveMonster(
    id: 'dark-magician-girl',
    name: '黑魔导女孩',
    code: 38033121,
    description: '黑魔术少女 · 金发蓝袍，手持螺旋短杖',
    accent: Color(0xFFFF95C6),
  ),
  LiveMonster(
    id: 'red-eyes-black-dragon',
    name: '真红眼黑龙',
    code: 74677422,
    description: '漆黑甲壳，赤瞳獠牙',
    accent: Color(0xFFFF4D4D),
  ),
  LiveMonster(
    id: 'legendary-exodia-incarnate',
    name: '黑暗大法师（完整体）',
    code: 58604027,
    description: '召唤神 艾克佐迪亚 · 身披金甲，双拳挣脱锁链',
    accent: Color(0xFFF8BB54),
  ),
  LiveMonster(
    id: 'obelisk-the-tormentor',
    name: '欧贝利斯克之巨神兵',
    code: 10000000,
    description: '三幻神 · 巨神兵挥出神拳粉碎对手',
    accent: Color(0xFF579EFF),
  ),
  LiveMonster(
    id: 'slifer-the-sky-dragon',
    name: '奥西里斯之天空龙',
    code: 10000020,
    description: '三幻神 · 天空龙的力量随手牌数量增长',
    accent: Color(0xFFFF6558),
  ),
  LiveMonster(
    id: 'the-winged-dragon-of-ra',
    name: '太阳神之翼神龙',
    code: 10000010,
    description: '三幻神 · 金色双翼承载太阳神的火焰',
    accent: Color(0xFFFFD757),
  ),
  LiveMonster(
    id: 'rainbow-dragon',
    name: '究极宝玉神 虹龙',
    code: 79856792,
    description: '彩虹龙 · 汇聚七种宝玉兽的力量',
    accent: Color(0xFF85EADC),
  ),
  LiveMonster(
    id: 'blue-eyes-ultimate-dragon',
    name: '青眼究极龙',
    code: 23995346,
    description: '三体融合辉光，冰蓝圣辉',
    accent: Color(0xFF9FD6FF),
    metalColor: Color(0xFFE9F1FF),
    jointColor: Color(0xFF7A8DB0),
    glowColor: Color(0xFF9FD6FF),
  ),
];
