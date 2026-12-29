/// 扫一扫：相机扫码加入房间；桌面退化为粘贴邀请码。
///
/// 扫码基础能力来自 qr_code 包，本文件仅保留业务弹窗与样式 UI。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_code/qr_code.dart';

import 'package:biz/util/duel_invite.dart';

const QrCodeScanner _defaultScanner = MobileQrCodeScanner();

/// 当前平台是否支持实时取景扫码（仅移动端；桌面走粘贴兜底）。
bool get isRoomQrScanCameraSupported => _defaultScanner.isCameraSupported;

/// 打开扫码弹窗，返回扫到 / 粘贴到的原始文本。
///
/// 返回的只是原文：解析交给 [DuelInvite.tryParse]，选择环境与真正进房由
/// 宿主 app 负责（模块不依赖建房/进房逻辑）。
Future<String?> showRoomQrScanDialog(
  BuildContext context, {
  bool? cameraSupported,
  QrCodeScanner? scanner,
}) {
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.88),
    builder: (_) =>
        RoomQrScanDialog(cameraSupported: cameraSupported, scanner: scanner),
  );
}

/// 扫码弹窗：相机取景（移动端）或粘贴输入（桌面/Web、相机不可用时）。
class RoomQrScanDialog extends StatefulWidget {
  const RoomQrScanDialog({
    super.key,
    this.cameraSupported,
    this.scanner,
    this.pickImage = pickQrFromGallery,
  });

  final Future<String?> Function() pickImage;

  /// 覆盖「当前平台是否取景扫码」；为空时按平台能力判断。
  ///
  /// 宿主在明确知道拿不到相机（如 Web/桌面构建）或测试里固定走粘贴兜底时传入。
  final bool? cameraSupported;

  /// 可注入的扫码能力实现；默认使用 qr_code 包的平台实现。
  final QrCodeScanner? scanner;

  @override
  State<RoomQrScanDialog> createState() => _RoomQrScanDialogState();
}

class _RoomQrScanDialogState extends State<RoomQrScanDialog> {
  static const Color _bg = Color(0xFF05070F);
  static const Color _line = Color(0xFF1B3A52);
  static const Color _accent = Color(0xFF22D3EE);

  final TextEditingController _text = TextEditingController();
  late final QrCodeScanner _scanner = widget.scanner ?? _defaultScanner;
  QrScanSession? _session;
  StreamSubscription<String>? _payloadSub;
  late bool _camera = widget.cameraSupported ?? _scanner.isCameraSupported;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    if (_camera) _openSession();
  }

  void _openSession() {
    if (_session != null) return;
    final session = _scanner.createSession();
    _session = session;
    _payloadSub = session.payloads.listen((raw) {
      if (!_picking && mounted) _finish(raw);
    });
  }

  Future<void> _disposeSession() async {
    final sub = _payloadSub;
    _payloadSub = null;
    await sub?.cancel();
    final session = _session;
    _session = null;
    if (session != null) await session.dispose();
  }

  @override
  void dispose() {
    final sub = _payloadSub;
    _payloadSub = null;
    if (sub != null) unawaited(sub.cancel());
    final session = _session;
    _session = null;
    if (session != null) unawaited(session.dispose());
    _text.dispose();
    super.dispose();
  }

  void _finish(String raw) {
    final value = raw.trim();
    if (_finished ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        value.isEmpty) {
      return;
    }
    _finished = true;
    Navigator.of(context).pop(value);
  }

  bool _picking = false;
  String? _error;

  Future<void> _gallery() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final raw = await widget.pickImage();
      if (mounted && raw != null) _finish(raw);
    } on FormatException {
      _error = '未识别到二维码，请换一张图片';
    } catch (_) {
      _error = '无法读取图片，请重试或手动输入';
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _toCamera() {
    _openSession();
    setState(() => _camera = true);
  }

  void _toManual() {
    setState(() => _camera = false);
    unawaited(_disposeSession());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: Container(
        width: 340,
        decoration: BoxDecoration(
          color: _bg,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(6),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: SingleChildScrollView(
          primary: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text(
                    '扫码加入房间',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const ValueKey('qr-scan-close'),
                    visualDensity: VisualDensity.compact,
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_camera) _cameraView() else _manualView(),
              const SizedBox(height: 8),
              Text(
                _camera ? '把好友的邀请二维码放进取景框' : '粘贴邀请链接或房间号',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
              const SizedBox(height: 4),
              if (_error != null)
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.amber),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  if (_scanner.isCameraSupported)
                    TextButton.icon(
                      onPressed: _picking ? null : _gallery,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(_picking ? '识别中…' : '从相册识别'),
                    ),
                  if (_camera ||
                      (widget.cameraSupported ?? _scanner.isCameraSupported))
                    TextButton(
                      key: const ValueKey('qr-scan-toggle-mode'),
                      onPressed: _picking
                          ? null
                          : (_camera ? _toManual : _toCamera),
                      child: Text(_camera ? '手动输入' : '改用相机扫码'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cameraView() {
    final session = _session;
    if (session == null) {
      return const SizedBox.shrink();
    }
    return AspectRatio(
      aspectRatio: (306 / (MediaQuery.sizeOf(context).height * .52)).clamp(
        1.0,
        3.0,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Stack(
          fit: StackFit.expand,
          children: [
            session.buildPreview(
              placeholderBuilder: (context) => const ColoredBox(
                color: Colors.black,
                child: Center(
                  child: Text(
                    '相机启动中…',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              ),
              errorBuilder: (context, failure) => _cameraError(failure),
            ),
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(color: _accent, width: 2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cameraError(QrScanFailure failure) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, color: Colors.white38),
              const SizedBox(height: 8),
              const Text(
                '无法打开相机',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                failure.code,
                style: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: _toManual, child: const Text('改用手动输入')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _manualView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('qr-scan-input'),
          controller: _text,
          autofocus: true,
          textInputAction: TextInputAction.done,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: InputDecoration(
            suffixIcon: IconButton(
              tooltip: '粘贴邀请码',
              icon: const Icon(Icons.content_paste, size: 18, color: _accent),
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (!mounted || data?.text == null) return;
                _text.text = data!.text!.trim();
              },
            ),
            hintText: 'uniygo://duel?room=462890',
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 11),
            isDense: true,
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: _line),
            ),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: _accent),
            ),
          ),
          onSubmitted: _finish,
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const ValueKey('qr-scan-submit'),
          onPressed: () => _finish(_text.text),
          child: const Text('加入'),
        ),
      ],
    );
  }
}
