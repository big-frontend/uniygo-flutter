/// MyCard 账号体系统一 Provider/Notifier：把认证 API 客户端与登录态
/// （含 SharedPreferences 持久化）组合成单一入口。
///
/// 能力一览（规范均核实自 YGOMobile-cn-ko-en 源码）：
///  - 登录：[MyCardAccountNotifier.signIn]（POST /accounts/signin，成功自动写入登录态并持久化）；
///  - 退出登录：[MyCardAccountNotifier.signOut]（纯本地清登录态；有网页 SSO
///    会话时可用 [MyCardAccountNotifier.getSsoLogoutUrl] 构造登出地址）；
///  - 注册：无 API，网页流程，宿主用 WebView/浏览器打开 [MyCardAccountNotifier.signUpUrl]；
///  - 个人信息：[MyCardAccountNotifier.fetchProfile] / [MyCardAccountNotifier.userProfileUrl]；
///  - u16Secret：[MyCardAccountNotifier.fetchU16Secret]（匹配/房间认证密钥）。
library;

import 'dart:async';
import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mycard_account.dart';
import 'src/mycard_auth_service.dart';

export 'mycard_account.dart';

part 'mycard_account_provider.g.dart';

/// 宿主持久化当前登录态的 SharedPreferences 键。
const _kAccountKey = 'mycard_account';
const _entryKey = 'login_entry_completed';

/// 认证 API 客户端 Provider（无状态，可测试替换）。
@Riverpod(keepAlive: true)
MyCardAuthService myCardAuthService(Ref ref) {
  final service = MyCardAuthService();
  ref.onDispose(service.dispose);
  return service;
}

/// MyCard 账号状态：状态为当前登录账号（未登录为 null），带
/// SharedPreferences 持久化。
///
/// build() 先返回未登录；随后异步读盘并覆盖 state。读盘完成前若已经
/// 登录/退出（用户操作），不再用旧持久化数据覆盖。
@Riverpod(keepAlive: true)
class MyCardAccountNotifier extends _$MyCardAccountNotifier {
  Future<void>? _loadFuture;
  bool _mutated = false;
  bool _entryCompleted = false;

  /// 仅决定启动页分流，游客仍需登录才能使用账号功能。
  bool get skipLoginOnLaunch => _entryCompleted || isLoggedIn;

  Future<void> rememberEntry() async {
    _entryCompleted = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_entryKey, true);
  }

  @override
  MyCardAccount? build() {
    _loadFuture ??= _load();
    return null;
  }

  /// 启动路由必须等待恢复完成，不能把加载期间的 null 当作未登录。
  Future<void> ensureLoaded() => _loadFuture ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    _entryCompleted = _entryCompleted || prefs.getBool(_entryKey) == true;
    final raw = prefs.getString(_kAccountKey);
    if (_mutated || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      state = MyCardAccount.fromJson(decoded.cast<String, dynamic>());
    } on FormatException {
      // 损坏的持久化数据按未登录处理。
    } on TypeError {
      // 字段类型异常同样按未登录处理。
    }
    // 兼容升级前已登录的用户。
    if (state != null && !_entryCompleted) await rememberEntry();
  }

  // ── 网页流程常量（无 API，宿主用 WebView/浏览器打开） ─────────────

  /// 注册页 URL（https://accounts.moecube.com/signup）。
  static const String signUpUrl = MyCardEndpoints.signUpUrl;

  /// 个人资料网页 URL（https://accounts.moecube.com/profiles）。
  static const String userProfileUrl = MyCardEndpoints.userProfileUrl;

  // ── 登录态 ───────────────────────────────────────────────────────

  /// 当前登录账号；未登录为 null。
  MyCardAccount? get account => state;

  /// 是否已登录。
  bool get isLoggedIn => state != null;

  // ── 登录 / 退出 ──────────────────────────────────────────────────

  /// 用户名密码登录（POST /accounts/signin，字段名 account）。
  ///
  /// 成功：写入登录态并持久化，返回账号。
  /// 失败：抛 [MyCardAuthException]（消息可直接展示），登录态不变。
  Future<MyCardAccount> signIn(String username, String password) async {
    final account = await ref
        .read(myCardAuthServiceProvider)
        .signInWithPassword(username.trim(), password);
    _mutated = true;
    state = account;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccountKey, jsonEncode(account.toJson()));
    await rememberEntry();
    return account;
  }

  /// 退出登录：纯本地清除登录态并持久化（无服务端 API，
  /// 对应 YGOMobile MycardFragment.performLogout 的清空逻辑；
  /// 断开对决服务连接由宿主自行处理）。
  void signOut() {
    _mutated = true;
    state = null;
    unawaited(_clearPersisted());
  }

  Future<void> _clearPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccountKey);
  }

  /// 构造 SSO 网页登出地址（MyCard.getMCLogoutUrl 同款）：
  /// `https://accounts.moecube.com/signin?sso=<base64("return_sso_url=" + urlencode(homeUrl))>`
  ///
  /// 仅用于清理网页 SSO 会话（如宿主内嵌 WebView 登录过账号站点）；
  /// 纯 API 登录的登出见 [signOut]。
  static String getSsoLogoutUrl({
    String homeUrl = MyCardEndpoints.defaultSsoHomeUrl,
  }) {
    final payload = 'return_sso_url=${Uri.encodeComponent(homeUrl)}';
    final sso = base64Encode(utf8.encode(payload));
    return Uri.parse(
      MyCardEndpoints.ssoSignInUrl,
    ).replace(queryParameters: {'sso': sso}).toString();
  }

  // ── 个人信息 / 密钥 ───────────────────────────────────────────────

  /// 查询用户公开个人信息（GET /accounts/users/{username}.json）；
  /// 用户不存在返回 null。
  Future<MyCardAccount?> fetchProfile(String username) =>
      ref.read(myCardAuthServiceProvider).fetchUserInfo(username);

  /// 获取当前登录账号的 u16Secret（匹配与房间认证的时间轮换密钥，
  /// 按需重新获取）。未登录 / token 为空抛 [MyCardAuthException]。
  Future<int> fetchU16Secret() =>
      ref.read(myCardAuthServiceProvider).fetchU16Secret(account?.token ?? '');
}
