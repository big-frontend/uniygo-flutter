enum EnvType { production, staging, env408, env1103, env1209 }

class EnvConfig {
  final EnvType type;
  final String name;
  final String cardImageUrl;
  final String cardDatabaseUrl;
  final String? stagingCards;
  final String? stagingVersion;

  /// 内置禁限表无需下载。
  final String? lflistUrl;
  final String stringsUrl;

  EnvConfig({
    required this.type,
    required this.name,
    required this.cardImageUrl,
    required this.cardDatabaseUrl,
    this.stagingCards,
    this.stagingVersion,
    required this.lflistUrl,
    required this.stringsUrl,
  });

  static EnvConfig production = EnvConfig(
    type: EnvType.production,
    name: '正式环境',
    // Web 端卡图经浏览器 fetch/CanvasKit 读取，图源必须返回 CORS 头：
    // 233 CDN 的 JPEG 不返回 Access-Control-Allow-Origin，浏览器会拦截；
    // 改用 cdn02（与 neos-ts 相同，带 CORS、30 天缓存、WebP 体积更小）。
    // 旧 moecube 的 cdntx 地址保留为 CardImageLoader 的备用源。
    cardImageUrl:
        'https://cdn02.moecube.com:444/images/ygopro-images-zh-CN/{code}.webp',
    cardDatabaseUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/cards.cdb',
    lflistUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/lflist.conf',
    stringsUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/strings.conf',
  );

  static EnvConfig staging = EnvConfig(
    type: EnvType.staging,
    name: '预发环境',
    cardImageUrl:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/pics/{code}.jpg',
    cardDatabaseUrl:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/test-release.cdb',
    stagingCards:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/test-release.json',
    stagingVersion:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/version.txt',
    lflistUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/lflist.conf',
    stringsUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/strings.conf',
  );

  static EnvConfig env408 = EnvConfig(
    type: EnvType.env408,
    name: '408环境',
    cardImageUrl:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/pics/{code}.jpg',
    cardDatabaseUrl:
        'https://cdn02.moecube.com:444/ygopro-super-pre/data/test-release.cdb',
    lflistUrl:
        'https://cdn02.moecube.com:444/cn-database/env408-zh-CN/expansions/lflist.conf',
    stringsUrl:
        'https://cdn02.moecube.com:444/ygopro-database/zh-CN/strings.conf',
  );

  static final env1103 = _classic(EnvType.env1103, '1103环境');
  static final env1209 = _classic(EnvType.env1209, '1209环境');

  static EnvConfig _classic(EnvType type, String name) => EnvConfig(
    type: type,
    name: name,
    cardImageUrl: production.cardImageUrl,
    cardDatabaseUrl: production.cardDatabaseUrl,
    lflistUrl: null,
    stringsUrl: production.stringsUrl,
  );

  String getCardImageUrl(int code) {
    return cardImageUrl.replaceAll('{code}', code.toString());
  }

  static EnvConfig fromType(EnvType type) {
    switch (type) {
      case EnvType.production:
        return production;
      case EnvType.staging:
        return staging;
      case EnvType.env408:
        return env408;
      case EnvType.env1103:
        return env1103;
      case EnvType.env1209:
        return env1209;
    }
  }
}
