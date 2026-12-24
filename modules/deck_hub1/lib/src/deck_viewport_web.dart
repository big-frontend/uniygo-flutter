import 'package:web/web.dart' as web;

int _pages = 0;
String? _previousViewport;

/// Flutter 启动时会重建 viewport。只在卡组页面显示期间允许内容延伸至缺口区域。
void Function() holdImmersiveMode() {
  final viewport =
      web.document.querySelector('meta[name="viewport"]')
          as web.HTMLMetaElement?;
  if (viewport == null) return () {};
  if (++_pages == 1) {
    _previousViewport = viewport.content;
    final settings = viewport.content
        .split(',')
        .where((v) => !v.trim().startsWith('viewport-fit'));
    viewport.content = [...settings, 'viewport-fit=cover'].join(',');
  }
  return () {
    if (--_pages == 0) {
      viewport.content = _previousViewport!;
      _previousViewport = null;
    }
  };
}
