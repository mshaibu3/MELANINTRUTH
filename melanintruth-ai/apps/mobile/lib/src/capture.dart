import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'capture_framing.dart';
import 'lighting.dart';
import 'person_detection.dart';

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
    this.aspectRatio = 'original',
    this.cropApplied = false,
    this.sourceWidth,
    this.sourceHeight,
  });

  final int width;
  final int height;
  final String cameraName;
  final String lensDirection;
  final String resolutionPreset;
  final DateTime capturedAt;
  final String aspectRatio;
  final bool cropApplied;
  final int? sourceWidth;
  final int? sourceHeight;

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
    'aspect_ratio': aspectRatio,
    'crop_applied': cropApplied,
    if (sourceWidth != null) 'source_width': sourceWidth!,
    if (sourceHeight != null) 'source_height': sourceHeight!,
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
    CaptureAspect initialAspect = CaptureAspect.fourThree,
    CameraDeviceLoader? cameraLoader,
    PersonRegionDetector Function()? personDetectorFactory,
  }) : _cameraLoader = cameraLoader ?? availableCameras,
       _personDetectorFactory =
           personDetectorFactory ?? OnDevicePersonRegionDetector.new,
       _captureAspect = initialAspect,
       _activeLens = preferredLens;

  final CameraLensDirection preferredLens;
  final bool require4k;
  final CameraDeviceLoader _cameraLoader;
  final PersonRegionDetector Function() _personDetectorFactory;
  CameraLensDirection _activeLens;
  CaptureAspect _captureAspect;
  CameraController? _controller;
  PersonRegionDetector? _personDetector;
  PersonMeteringRegion? _manualPersonRegion;
  final ValueNotifier<CameraLightingAssessment> lighting = ValueNotifier(
    CameraLightingAssessment.measuring,
  );
  bool _adaptiveExposure = true;
  bool _analysingFrame = false;
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastExposureAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastPersonMeterAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _streamGeneration = 0;
  double _minExposureOffset = -1;
  double _maxExposureOffset = 1;
  double _currentExposureOffset = 0;

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  CameraLensDirection get activeLens => _activeLens;
  bool get adaptiveExposure => _adaptiveExposure;
  double get minExposureOffset => _minExposureOffset;
  double get maxExposureOffset => _maxExposureOffset;
  double get currentExposureOffset => _currentExposureOffset;
  CaptureAspect get captureAspect => _captureAspect;
  Widget? get previewWidget =>
      isInitialized ? CameraPreview(_controller!) : null;

  void setCaptureAspect(CaptureAspect aspect) {
    _captureAspect = aspect;
    _manualPersonRegion = null;
  }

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
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    await _controller?.dispose();
    _controller = controller;
    try {
      await controller.initialize();
      // Flash would materially change visible skin appearance. Professional
      // capture therefore fails closed if the native camera cannot guarantee
      // that flash is disabled.
      await controller.setFlashMode(FlashMode.off);
      await _configureMetering(controller);
      await _startLightingAnalysis(controller);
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
    _manualPersonRegion = PersonMeteringRegion(
      left: (point.dx - 0.18).clamp(0.0, 1.0),
      top: (point.dy - 0.24).clamp(0.0, 1.0),
      right: (point.dx + 0.18).clamp(0.0, 1.0),
      bottom: (point.dy + 0.30).clamp(0.0, 1.0),
      confidence: 1,
      source: PersonRegionSource.manual,
    );
    var metered = false;
    try {
      await controller.setFocusPoint(point);
      metered = true;
    } on CameraException {
      // Some fixed-focus front cameras still support exposure metering.
    }
    try {
      await controller.setExposurePoint(point);
      metered = true;
    } on CameraException {
      // Some cameras expose focus but not a separate metering point.
    }
    if (!metered) {
      throw const CaptureException(
        'Tap-to-focus and metering are unavailable on this camera. Automatic camera metering remains active.',
      );
    }
  }

  Future<void> setAdaptiveExposure(bool enabled) async {
    _adaptiveExposure = enabled;
    if (enabled) {
      await _applyAdaptiveExposure(lighting.value);
    }
  }

  Future<void> setExposureCompensation(double offset) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    _adaptiveExposure = false;
    final target = offset
        .clamp(_minExposureOffset, _maxExposureOffset)
        .toDouble();
    try {
      _currentExposureOffset = await controller.setExposureOffset(target);
    } on CameraException {
      throw const CaptureException(
        'Manual exposure compensation is unavailable on this camera.',
      );
    }
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    _streamGeneration++;
    _analysingFrame = false;
    lighting.value = CameraLightingAssessment.measuring;
    _manualPersonRegion = null;
    if (controller?.value.isStreamingImages ?? false) {
      try {
        await controller?.stopImageStream();
      } on CameraException {
        // Disposal remains safe even when a platform has already stopped it.
      }
    }
    await controller?.dispose();
    final detector = _personDetector;
    _personDetector = null;
    await detector?.close();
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
      final wasStreaming = controller.value.isStreamingImages;
      if (wasStreaming) {
        _streamGeneration++;
        _analysingFrame = false;
        await controller.stopImageStream();
      }
      XFile file;
      try {
        file = await controller.takePicture();
      } finally {
        if (wasStreaming && controller.value.isInitialized) {
          await _startLightingAnalysis(controller);
        }
      }
      final originalBytes = await file.readAsBytes();
      if (originalBytes.isEmpty) {
        throw const CaptureException('The camera returned an empty image.');
      }
      final contentType = _contentType(file.name);
      late final FramedCapture framed;
      try {
        framed = await frameCapture(
          bytes: originalBytes,
          contentType: contentType,
          aspect: _captureAspect,
        );
      } on FormatException catch (error) {
        throw CaptureException(error.message);
      }
      if (framed.bytes.lengthInBytes > maxCaptureBytes) {
        throw const CaptureException(
          'The 4K capture exceeds the secure 25 MB upload limit.',
        );
      }
      final metadata = CaptureMetadata(
        width: framed.width,
        height: framed.height,
        cameraName: controller.description.name,
        lensDirection: controller.description.lensDirection.name,
        resolutionPreset: ResolutionPreset.max.name,
        capturedAt: DateTime.now().toUtc(),
        aspectRatio: _captureAspect.metadataValue,
        cropApplied: framed.cropApplied,
        sourceWidth: framed.sourceWidth,
        sourceHeight: framed.sourceHeight,
      );
      if (require4k && !metadata.isAtLeast4K) {
        throw CaptureException(
          'The ${_captureAspect.label} crop returned '
          '${framed.width}×${framed.height}. A professional capture requires '
          'at least 3840×2160 equivalent detail. Choose another ratio or use '
          'a higher-resolution rear camera.',
        );
      }
      return CapturedImage(
        bytes: framed.bytes,
        contentType: contentType,
        fileName: _framedFileName(file.name, _captureAspect),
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

  Future<void> _configureMetering(CameraController controller) async {
    try {
      await controller.setExposureMode(ExposureMode.auto);
    } on CameraException {
      // Fixed exposure mode can still expose an offset control.
    }
    try {
      await controller.setFocusMode(FocusMode.auto);
    } on CameraException {
      // Fixed-focus cameras can still use centre-weighted exposure.
    }
    try {
      await controller.setExposurePoint(const Offset(0.5, 0.45));
    } on CameraException {
      // The platform's default metering region remains in effect.
    }
    try {
      final nativeMin = await controller.getMinExposureOffset();
      final nativeMax = await controller.getMaxExposureOffset();
      _minExposureOffset = nativeMin.clamp(-1.0, 1.5).toDouble();
      _maxExposureOffset = nativeMax.clamp(-1.0, 1.5).toDouble();
      _currentExposureOffset = await controller.setExposureOffset(0);
    } on CameraException {
      _minExposureOffset = -1;
      _maxExposureOffset = 1;
      _currentExposureOffset = 0;
    }
  }

  Future<void> _startLightingAnalysis(CameraController controller) async {
    if (controller.value.isStreamingImages || !controller.value.isInitialized) {
      return;
    }
    try {
      final generation = ++_streamGeneration;
      await controller.startImageStream((image) {
        final now = DateTime.now();
        if (_analysingFrame ||
            now.difference(_lastFrameAt) < const Duration(milliseconds: 650)) {
          return;
        }
        _lastFrameAt = now;
        unawaited(_analyseFrame(image, generation));
      });
    } on CameraException {
      lighting.value = CameraLightingAssessment.measuring;
    }
  }

  Future<void> _analyseFrame(CameraImage image, int generation) async {
    if (generation != _streamGeneration) return;
    _analysingFrame = true;
    try {
      PersonMeteringRegion? personRegion = _manualPersonRegion;
      final controller = _controller;
      if (personRegion == null &&
          controller != null &&
          controller.value.isInitialized) {
        try {
          final detector = _personDetector ??= _personDetectorFactory();
          personRegion = await detector.detect(
            image: image,
            camera: controller.description,
            deviceOrientation: controller.value.deviceOrientation,
          );
        } on Object {
          // Detection fails closed to manual/centre metering without blocking
          // the camera or exposing frame data.
        }
      }
      final assessment = assessCameraImage(image, personRegion: personRegion);
      if (generation != _streamGeneration) return;
      lighting.value = assessment;
      if (_adaptiveExposure && personRegion != null) {
        await _meterDetectedPerson(personRegion);
      }
      if (_adaptiveExposure) await _applyAdaptiveExposure(assessment);
    } finally {
      if (generation == _streamGeneration) _analysingFrame = false;
    }
  }

  Future<void> _meterDetectedPerson(PersonMeteringRegion region) async {
    final controller = _controller;
    final now = DateTime.now();
    if (controller == null ||
        !controller.value.isInitialized ||
        now.difference(_lastPersonMeterAt) <
            const Duration(milliseconds: 1200)) {
      return;
    }
    _lastPersonMeterAt = now;
    try {
      await controller.setExposurePoint(
        Offset(region.previewCenterX, region.previewCenterY),
      );
    } on CameraException {
      // Exposure compensation and guidance remain available.
    }
    try {
      await controller.setFocusPoint(
        Offset(region.previewCenterX, region.previewCenterY),
      );
    } on CameraException {
      // Fixed-focus cameras still benefit from person-aware exposure.
    }
  }

  Future<void> _applyAdaptiveExposure(
    CameraLightingAssessment assessment,
  ) async {
    final controller = _controller;
    final now = DateTime.now();
    if (controller == null ||
        !controller.value.isInitialized ||
        now.difference(_lastExposureAt) < const Duration(milliseconds: 900)) {
      return;
    }
    final requested = assessment.suggestedExposureEv
        .clamp(_minExposureOffset, _maxExposureOffset)
        .toDouble();
    final response = switch (assessment.condition) {
      CameraLightingCondition.harshLight => 0.60,
      CameraLightingCondition.backlit => 0.42,
      CameraLightingCondition.lowLight => 0.38,
      CameraLightingCondition.balanced => 0.28,
      CameraLightingCondition.measuring => 0.20,
    };
    final smoothed =
        (_currentExposureOffset * (1 - response) + requested * response)
            .clamp(_minExposureOffset, _maxExposureOffset)
            .toDouble();
    if ((smoothed - _currentExposureOffset).abs() < 0.08) return;
    _lastExposureAt = now;
    try {
      _currentExposureOffset = await controller.setExposureOffset(smoothed);
    } on CameraException {
      // The guidance remains useful on fixed-exposure cameras.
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

  String _framedFileName(String name, CaptureAspect aspect) {
    final dot = name.lastIndexOf('.');
    final suffix = aspect == CaptureAspect.fourThree ? '4x3' : '9x16';
    if (dot <= 0) return '${name}_$suffix.jpg';
    return '${name.substring(0, dot)}_$suffix${name.substring(dot)}';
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
    final isSof =
        (marker >= 0xc0 && marker <= 0xc3) ||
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
