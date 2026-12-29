import 'dart:async';
import 'package:image_picker/image_picker.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'qr_scanner.dart';

/// 基于 mobile_scanner 的平台默认扫码能力。
class MobileQrCodeScanner implements QrCodeScanner {
  const MobileQrCodeScanner();

  @override
  bool get isCameraSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  QrScanSession createSession() => _MobileQrScanSession();
}

class _MobileQrScanSession implements QrScanSession {
  _MobileQrScanSession() {
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
    _controller.addListener(_syncState);
    _barcodesSub = _controller.barcodes.listen(
      _onCapture,
      onError: _onBarcodeStreamError,
    );
    _syncState();
  }

  late final MobileScannerController _controller;
  late final StreamSubscription<BarcodeCapture> _barcodesSub;
  final StreamController<String> _payloads =
      StreamController<String>.broadcast();
  final ValueNotifier<QrScanState> _state = ValueNotifier<QrScanState>(
    const QrScanState(),
  );
  bool _disposed = false;

  @override
  Stream<String> get payloads => _payloads.stream;

  @override
  ValueListenable<QrScanState> get state => _state;

  void _syncState() {
    if (_disposed) return;
    final value = _controller.value;
    final error = value.error;
    _state.value = QrScanState(
      isRunning: value.isRunning,
      failure: error == null ? null : _failureOf(error),
    );
  }

  QrScanFailure _failureOf(MobileScannerException error) => QrScanFailure(
    code: error.errorCode.name,
    message: error.errorDetails?.message ?? error.errorCode.message,
  );

  void _onCapture(BarcodeCapture capture) {
    if (_disposed) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.trim().isNotEmpty) {
        _payloads.add(value);
      }
    }
  }

  void _onBarcodeStreamError(Object error, StackTrace stackTrace) {
    if (_disposed) return;
    _state.value = QrScanState(
      isRunning: _state.value.isRunning,
      failure: QrScanFailure(code: 'barcodeStream', message: '$error'),
    );
  }

  @override
  Widget buildPreview({
    BoxFit fit = BoxFit.cover,
    WidgetBuilder? placeholderBuilder,
    Widget Function(BuildContext context, QrScanFailure failure)? errorBuilder,
  }) {
    return MobileScanner(
      controller: _controller,
      fit: fit,
      placeholderBuilder: placeholderBuilder,
      errorBuilder: (context, error) {
        final failure = _failureOf(error);
        return errorBuilder?.call(context, failure) ?? const SizedBox.shrink();
      },
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_syncState);
    await _barcodesSub.cancel();
    await _payloads.close();
    _state.dispose();
    await _controller.dispose();
  }
}

/// 取消选择返回 null，图片中没有二维码则抛出 FormatException。
Future<String?> pickQrFromGallery() async {
  final image = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    requestFullMetadata: false,
  );
  if (image == null) return null;
  final result = await MobileScannerPlatform.instance.analyzeImage(
    image.path,
    formats: const [BarcodeFormat.qrCode],
  );
  for (final barcode in result?.barcodes ?? const <Barcode>[]) {
    final value = barcode.rawValue?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  throw const FormatException('未识别到二维码');
}
