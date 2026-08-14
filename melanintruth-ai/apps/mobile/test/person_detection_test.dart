import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:melanintruth_mobile/src/lighting.dart';
import 'package:melanintruth_mobile/src/person_detection.dart';

void main() {
  test('selects a face region instead of similarly dark objects', () {
    final region = personRegionFromFaceBoxes(
      const [Rect.fromLTWH(40, 500, 80, 80), Rect.fromLTWH(410, 250, 180, 190)],
      processedSize: const Size(1000, 1000),
      rotation: InputImageRotation.rotation0deg,
    );

    expect(region, isNotNull);
    expect(region!.source, PersonRegionSource.face);
    expect(region.centerX, closeTo(0.50, 0.02));
    expect(region.centerY, inInclusiveRange(0.30, 0.42));
    expect(region.confidence, greaterThan(0.90));
  });

  test('uses confident head landmarks when a face box is unavailable', () {
    final region = personRegionFromPoseLandmarks(
      const [
        PersonLandmark(
          type: PoseLandmarkType.nose,
          x: 500,
          y: 220,
          likelihood: 0.92,
        ),
        PersonLandmark(
          type: PoseLandmarkType.leftEye,
          x: 470,
          y: 200,
          likelihood: 0.88,
        ),
        PersonLandmark(
          type: PoseLandmarkType.rightEye,
          x: 530,
          y: 200,
          likelihood: 0.90,
        ),
        PersonLandmark(
          type: PoseLandmarkType.leftShoulder,
          x: 400,
          y: 360,
          likelihood: 0.84,
        ),
        PersonLandmark(
          type: PoseLandmarkType.rightShoulder,
          x: 600,
          y: 360,
          likelihood: 0.86,
        ),
      ],
      processedSize: const Size(1000, 1000),
      rotation: InputImageRotation.rotation0deg,
    );

    expect(region, isNotNull);
    expect(region!.source, PersonRegionSource.poseHead);
    expect(region.centerX, closeTo(0.50, 0.03));
    expect(region.confidence, greaterThan(0.85));
  });

  test('maps rotated ML coordinates back to the sensor frame', () {
    final region = personRegionFromFaceBoxes(
      const [Rect.fromLTWH(100, 200, 200, 300)],
      processedSize: const Size(1000, 600),
      rotation: InputImageRotation.rotation90deg,
    );

    expect(region, isNotNull);
    expect(region!.previewLeft, lessThan(region.previewRight!));
    expect(region.left, lessThan(region.right));
    expect(region.top, lessThan(region.bottom));
    expect(region.previewCenterX, isNot(closeTo(region.centerX, 0.01)));
  });

  test('rejects low-confidence pose noise from furniture edges', () {
    final region = personRegionFromPoseLandmarks(
      const [
        PersonLandmark(
          type: PoseLandmarkType.nose,
          x: 100,
          y: 100,
          likelihood: 0.18,
        ),
        PersonLandmark(
          type: PoseLandmarkType.leftShoulder,
          x: 80,
          y: 180,
          likelihood: 0.22,
        ),
        PersonLandmark(
          type: PoseLandmarkType.rightShoulder,
          x: 120,
          y: 180,
          likelihood: 0.20,
        ),
      ],
      processedSize: const Size(640, 480),
      rotation: InputImageRotation.rotation0deg,
    );

    expect(region, isNull);
  });
}
