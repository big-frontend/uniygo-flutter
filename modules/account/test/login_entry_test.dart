import 'package:account_mycard/mycard_account_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<MyCardAccountNotifier> launch() async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final account = container.read(myCardAccountProvider.notifier);
    await account.ensureLoaded();
    return account;
  }

  test('首次启动和未作选择时显示登录页，游客重启后直接进入主页', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await launch()).skipLoginOnLaunch, isFalse);
    final guest = await launch();
    expect(guest.skipLoginOnLaunch, isFalse);
    await guest.rememberEntry();
    final next = await launch();
    expect(next.skipLoginOnLaunch, isTrue);
    expect(next.isLoggedIn, isFalse);
  });

  test('已有账号升级后直接进主页，退出后保留启动选择', () async {
    SharedPreferences.setMockInitialValues({
      'mycard_account': '{"id":1,"username":"test","token":"abc"}',
    });
    final account = await launch();
    expect(account.isLoggedIn, isTrue);
    expect(account.skipLoginOnLaunch, isTrue);
    account.signOut();
    await Future<void>.delayed(Duration.zero);
    final next = await launch();
    expect(next.isLoggedIn, isFalse);
    expect(next.skipLoginOnLaunch, isTrue);
  });
}
