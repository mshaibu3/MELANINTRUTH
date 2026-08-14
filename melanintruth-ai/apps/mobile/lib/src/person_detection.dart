import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'lighting.dart';

/// On-device, frame-local person localization used only for camera metering.
/// It performs no recognition, race/ethnicity inference, identification, or
/// biometric-template creation and never persists image frames or landmarks.
abstract interface class PersonRegionDetector {
  Future<PersonMeteringRegion?> detect({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  });

  Future<void> close();
}

class OnDevicePersonRegionDetector implements PersonRegionDetector {
  OnDevicePersonRegionDetector()
    : _faceDetector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.fast,
          enableTracking: true,
          minFaceSize: 0.06,
        ),
      ),
      _poseDetector = PoseDetector(
        options: PoseDetectorOptions(
          model: PoseDetectionModel.base,
          mode: PoseDetectionMode.stream,
        ),
      );

  final FaceDetector _faceDetector;
  final PoseDetector _poseDetector;
  bool _closed = false;

  @override
  Future<PersonMeteringRegion?> detect({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) async {
    if (_closed) return null;
    final prepared = _prepareInputImage(
      image: image,
      camera: camera,
      deviceOrientation: deviceOrientation,
    );
    if (prepared == null) return null;

    try {
      final faces = await _faceDetector.processImage(prepared.inputImage);
      final faceRegion = personRegionFromFaceBoxes(
        faces.map((face) => face.boundingBox),
        processedSize: prepared.processedSize,
        rotation: prepared.rotation,
      );
      if (faceRegion != null) return faceRegion;
    } on PlatformException {
      // Pose detection remains an independent fallback.
    }

    try {
      final poses = await _poseDetector.processImage(prepared.inputImage);
      if (poses.isEmpty) return null;
      final landmarks = poses.first.landmarks.values
          .map(
            (landmark) => PersonLandmark(
              type: landmark.type,
              x: landmark.x,
              y: landmark.y,
              likelihood: landmark.likelihood,
            ),
          )
          .toList(growable: false);
      return personRegionFromPoseLandmarks(
        landmarks,
        processedSize: prepared.processedSize,
        rotation: prepared.rotation,
      );
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await Future.wait([_faceDetector.close(), _poseDetector.close()]);
  }
}

class PersonLandmark {
  const PersonLandmark({
    required this.type,
    required this.x,
    required this.y,
    required this.likelihood,
  });

  final PoseLandmarkType type;
  final double x;
  final double y;
  final double likelihood;
}

PersonMeteringRegion? personRegionFromFaceBoxes(
  Iterable<Rect> boxes, {
  required Size processedSize,
  required InputImageRotation rotation,
}) {
  if (processedSize.isEmpty) return null;
  final candidates = boxes.where((box) => box.width > 0 && box.height > 0);
  if (candidates.isEmpty) return null;
  final best = candidates.reduce((current, candidate) {
    final currentScore = _faceScore(current, processedSize);
    final candidateScore = _faceScore(candidate, processedSize);
    return candidateScore > currentScore ? candidate : current;
  });
  final expanded = Rect.fromLTRB(
    best.left - best.width * 0.28,
    best.top - best.height * 0.35,
    best.right + best.width * 0.28,
    best.bottom + best.height * 0.48,
  );
  return _toSensorRegion(
    expanded,
    processedSize: processedSize,
    rotation: rotation,
    confidence: 0.94,
    source: PersonRegionSource.face,
  );
}

PersonMeteringRegion? personRegionFromPoseLandmarks(
  Iterable<PersonLandmark> landmarks, {
  required Size processedSize,
  required InputImageRotation rotation,
}) {
  if (processedSize.isEmpty) return null;
  final visible = landmarks
      .where((landmark) => landmark.likelihood >= 0.45)
      .toList(growable: false);
  if (visible.length < 3) return null;

  const headTypes = {
    PoseLandmarkType.nose,
    PoseLandmarkType.leftEye,
    PoseLandmarkType.rightEye,
    PoseLandmarkType.leftEar,
    PoseLandmarkType.rightEar,
    PoseLandmarkType.leftMouth,
    PoseLandmarkType.rightMouth,
  };
  final head = visible
      .where((landmark) => headTypes.contains(landmark.type))
      .toList(growable: false);
  final leftShoulder = _landmark(visible, PoseLandmarkType.leftShoulder);
  final rightShoulder = _landmark(visible, PoseLandmarkType.rightShoulder);

  if (head.length >= 2) {
    final centerX =
        head.map((point) => point.x).reduce((a, b) => a + b) / head.length;
    final centerY =
        head.map((point) => point.y).reduce((a, b) => a + b) / head.length;
    final shoulderSpan = leftShoulder != null && rightShoulder != null
        ? (leftShoulder.x - rightShoulder.x).abs()
        : processedSize.width * 0.20;
    final width = math.max(shoulderSpan * 0.62, processedSize.width * 0.10);
    final height = width * 1.35;
    final confidence =
        head.map((point) => point.likelihood).reduce((a, b) => a + b) /
        head.length;
    return _toSensorRegion(
      Rect.fromCenter(
        center: Offset(centerX, centerY + height * 0.12),
        width: width,
        height: height,
      ),
      processedSize: processedSize,
      rotation: rotation,
      confidence: confidence,
      source: PersonRegionSource.poseHead,
    );
  }

  final upperBody = visible
      .where(
        (point) =>
            point.type == PoseLandmarkType.leftShoulder ||
            point.type == PoseLandmarkType.rightShoulder ||
            point.type == PoseLandmarkType.leftHip ||
            point.type == PoseLandmarkType.rightHip,
      )
      .toList(growable: false);
  if (upperBody.length < 3) return null;
  final bounds = _boundsForLandmarks(
    upperBody,
  ).inflate(math.max(processedSize.width, processedSize.height) * 0.035);
  final confidence =
      upperBody.map((point) => point.likelihood).reduce((a, b) => a + b) /
      upperBody.length;
  return _toSensorRegion(
    bounds,
    processedSize: processedSize,
    rotation: rotation,
    confidence: confidence,
    source: PersonRegionSource.poseBody,
  );
}

class _PreparedInputImage {
  const _PreparedInputImage({
    required this.inputImage,
    required this.processedSize,
    required this.rotation,
  });

  final InputImage inputImage;
  final Size processedSize;
  final InputImageRotation rotation;
}

const _orientations = {
  DeviceOrientation.portraitUp: 0,
  DeviceOrientation.landscapeLeft: 90,
  DeviceOrientation.portraitDown: 180,
  DeviceOrientation.landscapeRight: 270,
};

_PreparedInputImage? _prepareInputImage({
  required CameraImage image,
  required CameraDescription camera,
  required DeviceOrientation deviceOrientation,
}) {
  if (image.planes.length != 1 || image.width <= 0 || image.height <= 0) {
    return null;
  }
  final sensorOrientation = camera.sensorOrientation;
  InputImageRotation? rotation;
  if (Platform.isIOS) {
    rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
  } else if (Platform.isAndroid) {
    var compensation = _orientations[deviceOrientation];
    if (compensation == null) return null;
    compensation = camera.lensDirection == CameraLensDirection.front
        ? (sensorOrientation + compensation) % 360
        : (sensorOrientation - compensation + 360) % 360;
    rotation = InputImageRotationValue.fromRawValue(compensation);
  }
  if (rotation == null) return null;

  final format = InputImageFormatValue.fromRawValue(image.format.raw);
  if (format == null ||
      (Platform.isAndroid && format != InputImageFormat.nv21) ||
      (Platform.isIOS && format != InputImageFormat.bgra8888)) {
    return null;
  }
  final plane = image.planes.first;
  final inputImage = InputImage.fromBytes(
    bytes: plane.bytes,
    metadata: InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: rotation,
      format: format,
      bytesPerRow: plane.bytesPerRow,
    ),
  );
  final processedSize =
      rotation == InputImageRotation.rotation90deg ||
          rotation == InputImageRotation.rotation270deg
      ? Size(image.height.toDouble(), image.width.toDouble())
      : Size(image.width.toDouble(), image.height.toDouble());
  return _PreparedInputImage(
    inputImage: inputImage,
    processedSize: processedSize,
    rotation: rotation,
  );
}

PersonMeteringRegion _toSensorRegion(
  Rect rect, {
  required Size processedSize,
  required InputImageRotation rotation,
  required double confidence,
  required PersonRegionSource source,
}) {
  final normalized = Rect.fromLTRB(
    (rect.left / processedSize.width).clamp(0.0, 1.0),
    (rect.top / processedSize.height).clamp(0.0, 1.0),
    (rect.right / processedSize.width).clamp(0.0, 1.0),
    (rect.bottom / processedSize.height).clamp(0.0, 1.0),
  );
  final points = <Offset>[
    Offset(normalized.left, normalized.top),
    Offset(normalized.right, normalized.top),
    Offset(normalized.right, normalized.bottom),
    Offset(normalized.left, normalized.bottom),
  ].map((point) => _processedToSensor(point, rotation)).toList();
  final left = points.map((point) => point.dx).reduce(math.min);
  final top = points.map((point) => point.dy).reduce(math.min);
  final right = points.map((point) => point.dx).reduce(math.max);
  final bottom = points.map((point) => point.dy).reduce(math.max);
  return PersonMeteringRegion(
    left: left.clamp(0.0, 1.0),
    top: top.clamp(0.0, 1.0),
    right: right.clamp(0.0, 1.0),
    bottom: bottom.clamp(0.0, 1.0),
    confidence: confidence.clamp(0.0, 1.0),
    source: source,
    previewLeft: normalized.left,
    previewTop: normalized.top,
    previewRight: normalized.right,
    previewBottom: normalized.bottom,
  );
}

Offset _processedToSensor(Offset point, InputImageRotation rotation) =>
    switch (rotation) {
      InputImageRotation.rotation0deg => point,
      InputImageRotation.rotation90deg => Offset(point.dy, 1 - point.dx),
      InputImageRotation.rotation180deg => Offset(1 - point.dx, 1 - point.dy),
      InputImageRotation.rotation270deg => Offset(1 - point.dy, point.dx),
    };

double _faceScore(Rect box, Size size) {
  final area = box.width * box.height / (size.width * size.height);
  final center = box.center;
  final dx = center.dx / size.width - 0.5;
  final dy = center.dy / size.height - 0.5;
  final centerPenalty = math.sqrt(dx * dx + dy * dy) * 0.08;
  return area - centerPenalty;
}

PersonLandmark? _landmark(
  Iterable<PersonLandmark> landmarks,
  PoseLandmarkType type,
) {
  for (final landmark in landmarks) {
    if (landmark.type == type) return landmark;
  }
  return null;
}

Rect _boundsForLandmarks(List<PersonLandmark> landmarks) {
  final xs = landmarks.map((point) => point.x);
  final ys = landmarks.map((point) => point.y);
  return Rect.fromLTRB(
    xs.reduce(math.min),
    ys.reduce(math.min),
    xs.reduce(math.max),
    ys.reduce(math.max),
  );
}
