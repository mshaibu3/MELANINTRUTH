import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

/// A 4K JPEG can exceed 10 MB. The client and API use the same 25 MB ceiling.
const maxCaptureBytes = 25 * 1024 * 1024;
const professionalCaptureMinimumWidth = 3840;
const professionalCaptureMinimumHeight = 2160;

class CaptureException implements Exception {
  const CaptureException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CapturedImage {
  CapturedImage({
    required this.bytes,
    required this.contentType,
    required this.fileName,
    this.metadata,
  }) : checksumSha256 = sha256.convert(bytes).toString();

  final Uint8List bytes;
  final String contentType;
  final String fileName;
  final String checksumSha256;
  final CaptureMetadata? metadata;

  int get sizeBytes => bytes.lengthInBytes;
}

/// Metadata is safe to send with an upload. It contains no face embeddings,
/// raw pixels, or biometric templates.
class CaptureMetadata {
  const CaptureMetadata({
    required this.width,
    required this.height,
    required this.cameraName,
    required this.lensDirection,
    required this.resolutionPreset,
    required this.capturedAt,
  });

  final int width;
  final int height;
  final String cameraName;
  final String lensDirection;
  final String resolutionPreset;
  final DateTime capturedAt;

  bool get isAtLeast4K =>
      _longSide(width, height) >= professionalCaptureMinimumWidth &&
      _shortSide(width, height) >= professionalCaptureMinimumHeight;

  Map<String, Object> toJson() => {
        'width': width,
        'height': height,
        'camera_name': cameraName,
        'lens_direction': lensDirection,
        'resolution_preset': resolutionPreset,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'is_at_least_4k': isAtLeast4K,
      };
}

abstract interface class CaptureSource {
  Future<CapturedImage> capture();
}

/// Native camera source used by production builds. `ResolutionPreset.max`
/// requests the highest supported mode; the encoded output is then inspected
/// and rejected unless it is genuinely at least 3840×2160. This prevents a
/// device from silently downgrading a professional capture to 1080p.
class ProfessionalCameraCaptureSource implements CaptureSource {
  ProfessionalCameraCaptureSource({
    this.preferredLens = CameraLensDirection.back,
    this.require4k = true,
    CameraDeviceLoader? cameraLoader,
  })  : _cameraLoader = cameraLoader ?? availableCameras,
        _activeLens = preferredLens;

  final CameraLensDirection preferredLens;
  final bool require4k;
  final CameraDeviceLoader _cameraLoader;
  CameraLensDirection _activeLens;
  CameraController? _controller;

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  CameraLensDirection get activeLens => _activeLens;
  Widget? get previewWidget =>
      isInitialized ? CameraPreview(_controller!) : null;

  Future<void> initialize() async {
    if (isInitialized) return;
    final cameras = await _cameraLoader();
    if (cameras.isEmpty) {
      throw const CaptureException('No camera is available on this device.');
    }
    final selected = cameras.firstWhere(
      (camera) => camera.lensDirection == _activeLens,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      selected,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    await _controller?.dispose();
    _controller = controller;
    try {
      await controller.initialize();
      // Flash would materially change visible skin appearance. Professional
      // capture therefore fails closed if the native camera cannot guarantee
      // that flash is disabled.
      await controller.setFlashMode(FlashMode.off);
    } on CameraException catch (error) {
      _controller = null;
      await controller.dispose();
      throw CaptureException(_cameraExceptionMessage(error));
    } on Object {
      _controller = null;
      await controller.dispose();
      rethrow;
    }
  }

  Future<void> switchLens() async {
    final cameras = await _cameraLoader();
    if (cameras.length < 2) {
      throw const CaptureException('This device exposes only one camera lens.');
    }
    final current = _controller?.description.lensDirection ?? _activeLens;
    final next = cameras.firstWhere(
      (camera) => camera.lensDirection != current,
      orElse: () => cameras.first,
    );
    _activeLens = next.lensDirection;
    await dispose();
    await initialize();
  }

  Future<void> focusAndMeter(Offset normalizedPoint) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CaptureException('The camera is not ready. Try again.');
    }
    final point = Offset(
      normalizedPoint.dx.clamp(0.0, 1.0).toDouble(),
      normalizedPoint.dy.clamp(0.0, 1.0).toDouble(),
    );
    try {
      await controller.setFocusPoint(point);
      await controller.setExposurePoint(point);
    } on CameraException {
      throw const CaptureException(
        'Tap-to-focus is unavailable on this camera. You can still capture using automatic focus.',
      );
    }
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }

  @override
  Future<CapturedImage> capture() async {
    try {
      await initialize();
      final controller = _controller;
      if (controller == null || !controller.value.isInitialized) {
        throw const CaptureException('The camera is not ready. Try again.');
      }
      await controller.setFlashMode(FlashMode.off);
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw const CaptureException('The camera returned an empty image.');
      }
      if (bytes.lengthInBytes > maxCaptureBytes) {
        throw const CaptureException(
          'The 4K capture exceeds the secure 25 MB upload limit.',
        );
      }
      final dimensions = parseImageDimensions(bytes);
      if (dimensions == null) {
        throw const CaptureException(
          'The camera returned an unreadable JPEG or PNG image.',
        );
      }
      final metadata = CaptureMetadata(
        width: dimensions.width,
        height: dimensions.height,
        cameraName: controller.description.name,
        lensDirection: controller.description.lensDirection.name,
        resolutionPreset: ResolutionPreset.max.name,
        capturedAt: DateTime.now().toUtc(),
      );
      if (require4k && !metadata.isAtLeast4K) {
        throw CaptureException(
          'This device returned ${dimensions.width}×${dimensions.height}. '
          'A professional capture requires at least 3840×2160 (4K).',
        );
      }
      return CapturedImage(
        bytes: bytes,
        contentType: _contentType(file.name),
        fileName: file.name,
        metadata: metadata,
      );
    } on CaptureException {
      rethrow;
    } on CameraException catch (error) {
      throw CaptureException(_cameraExceptionMessage(error));
    } on Object {
      throw const CaptureException(
        'Camera capture failed. Check camera permission and try again.',
      );
    }
  }

  String _contentType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    throw const CaptureException(
      'Only JPEG and PNG camera captures are supported.',
    );
  }

  String _cameraExceptionMessage(CameraException error) {
    switch (error.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
      case 'CameraAccessRestricted':
        return 'Camera permission was denied. Allow camera access to take a professional capture.';
      default:
        return 'Camera setup failed safely. Check camera permission and confirm that flash can be disabled.';
    }
  }
}

typedef CameraDeviceLoader = Future<List<CameraDescription>> Function();

class ImageDimensions {
  const ImageDimensions(this.width, this.height);

  final int width;
  final int height;
}

ImageDimensions? parseImageDimensions(Uint8List bytes) {
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[12] == 0x49 &&
      bytes[13] == 0x48 &&
      bytes[14] == 0x44 &&
      bytes[15] == 0x52) {
    return ImageDimensions(_readUint32BE(bytes, 16), _readUint32BE(bytes, 20));
  }
  if (bytes.length < 4 || bytes[0] != 0xff || bytes[1] != 0xd8) return null;
  var offset = 2;
  while (offset + 3 < bytes.length) {
    if (bytes[offset] != 0xff) {
      offset++;
      continue;
    }
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) return null;
    final marker = bytes[offset++];
    if (marker == 0xd9 || marker == 0xda || offset + 1 >= bytes.length) {
      return null;
    }
    final length = (bytes[offset] << 8) | bytes[offset + 1];
    if (length < 2 || offset + length > bytes.length) return null;
    final isSof = (marker >= 0xc0 && marker <= 0xc3) ||
        (marker >= 0xc5 && marker <= 0xc7) ||
        (marker >= 0xc9 && marker <= 0xcb) ||
        (marker >= 0xcd && marker <= 0xcf);
    if (isSof && length >= 7) {
      final height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      final width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      return ImageDimensions(width, height);
    }
    offset += length;
  }
  return null;
}

void validateCaptureResolution({
  required int width,
  required int height,
  int minimumWidth = professionalCaptureMinimumWidth,
  int minimumHeight = professionalCaptureMinimumHeight,
}) {
  if (_longSide(width, height) < minimumWidth ||
      _shortSide(width, height) < minimumHeight) {
    throw CaptureException(
      'This device returned $width×$height. A professional capture requires at least $minimumWidth×$minimumHeight.',
    );
  }
}

int _readUint32BE(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

int _longSide(int first, int second) => first > second ? first : second;
int _shortSide(int first, int second) => first < second ? first : second;

class ImagePickerCaptureSource implements CaptureSource {
  ImagePickerCaptureSource({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<CapturedImage> capture() async {
    final selected = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 100,
      requestFullMetadata: false,
    );
    if (selected == null) {
      throw const CaptureException(
        'Camera capture was cancelled or permission was not granted.',
      );
    }
    final bytes = await selected.readAsBytes();
    if (bytes.isEmpty) {
      throw const CaptureException('The camera returned an empty image.');
    }
    if (bytes.lengthInBytes > maxCaptureBytes) {
      throw const CaptureException(
        'The captured image exceeds the secure 25 MB upload limit.',
      );
    }
    return CapturedImage(
      bytes: bytes,
      contentType: _contentType(selected.name),
      fileName: selected.name,
      metadata: _metadata(bytes),
    );
  }

  String _contentType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    throw const CaptureException(
      'Only JPEG and PNG camera captures are supported.',
    );
  }
}

CaptureMetadata? _metadata(Uint8List bytes) {
  final dimensions = parseImageDimensions(bytes);
  if (dimensions == null) return null;
  return CaptureMetadata(
    width: dimensions.width,
    height: dimensions.height,
    cameraName: 'image_picker',
    lensDirection: 'unknown',
    resolutionPreset: 'device_default',
    capturedAt: DateTime.now().toUtc(),
  );
}

class PreviewCaptureSource implements CaptureSource {
  const PreviewCaptureSource();

  @override
  Future<CapturedImage> capture() async => CapturedImage(
        bytes: Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 0xd9]),
        contentType: 'image/jpeg',
        fileName: 'preview.jpg',
      );
}
