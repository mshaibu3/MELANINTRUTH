import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melanintruth_mobile/src/capture.dart';
import 'package:melanintruth_mobile/src/controller.dart';
import 'package:melanintruth_mobile/src/gallery.dart';
import 'package:melanintruth_mobile/src/gateway.dart';
import 'package:melanintruth_mobile/src/lighting.dart';
import 'package:melanintruth_mobile/src/models.dart';

class _RestoringGateway extends LocalPreviewGateway {
  const _RestoringGateway();

  @override
  Future<AuthSession?> restoreSession() async {
    return const AuthSession(
      accessToken: 'restored-access',
      sessionId: 'restored-session',
      refreshToken: 'rotated-refresh',
    );
  }

  @override
  Future<ConsentSnapshot> consentSnapshot({
    required AuthSession session,
  }) async {
    return const ConsentSnapshot(
      imageProcessing: true,
      cloudProcessing: true,
      modelImprovement: false,
    );
  }
}

class _RecordingCaptureGallery implements CaptureGallery {
  int saveCount = 0;

  @override
  Future<SavedCapture> saveOriginal(CapturedImage image) async {
    saveCount++;
    return const SavedCapture(fileName: 'MelaninTruth_test.jpg');
  }
}

Future<void> _signIn(ProviderContainer container) async {
  final controller = container.read(mobileControllerProvider.notifier);
  controller.continueFromWelcome();
  controller.setImageProcessingConsent(true);
  controller.setCloudProcessingConsent(true);
  controller.continueToSignIn();
  await controller.signIn(
    'controller@example.com',
    'CorrectHorseBatteryStaple123!',
  );
}

void main() {
  test('restores secure session only after consent revalidation', () async {
    final container = ProviderContainer(
      overrides: [gatewayProvider.overrideWithValue(const _RestoringGateway())],
    );
    addTearDown(container.dispose);

    container.read(mobileControllerProvider);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final state = container.read(mobileControllerProvider);
    expect(state.signedIn, isTrue);
    expect(state.stage, MobileStage.home);
    expect(state.requiredConsentGranted, isTrue);
    expect(state.modelImprovementConsent, isFalse);
  });

  test('rejects underexposed capture telemetry', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await _signIn(container);

    final controller = container.read(mobileControllerProvider.notifier);
    controller.startCapture();
    controller.updateBrightness(0.10);
    controller.assessCapture();

    final state = container.read(mobileControllerProvider);
    expect(state.stage, MobileStage.quality);
    expect(state.assessment?.quality, CaptureQuality.tooDark);
    expect(state.assessment?.isAcceptable, isFalse);
  });

  test(
    'accepts naturally deep centre luminance when scene detail is safe',
    () async {
      final source = ProfessionalCameraCaptureSource(
        cameraLoader: () async => const [],
      );
      final container = ProviderContainer(
        overrides: [captureSourceProvider.overrideWithValue(source)],
      );
      addTearDown(container.dispose);
      await _signIn(container);

      final controller = container.read(mobileControllerProvider.notifier);
      controller.startCapture();
      controller.registerCapturedImage(
        CapturedImage(
          bytes: Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xd9]),
          contentType: 'image/jpeg',
          fileName: 'deep-tone.jpg',
        ),
      );
      controller.updateNativeLighting(
        assessLightingSample(
          const LightingSample(
            averageLuma: 0.42,
            centerLuma: 0.19,
            shadowFraction: 0.30,
            highlightFraction: 0.04,
            contrast: 0.50,
          ),
        ),
      );
      controller.assessCapture();

      final state = container.read(mobileControllerProvider);
      expect(state.assessment?.quality, CaptureQuality.acceptable);
      expect(state.assessment?.brightness, 0.19);
      expect(state.assessment?.lightingQuality, greaterThan(0.80));
    },
  );

  test('rejects strong backlight from native camera evidence', () async {
    final source = ProfessionalCameraCaptureSource(
      cameraLoader: () async => const [],
    );
    final container = ProviderContainer(
      overrides: [captureSourceProvider.overrideWithValue(source)],
    );
    addTearDown(container.dispose);
    await _signIn(container);

    final controller = container.read(mobileControllerProvider.notifier);
    controller.startCapture();
    controller.registerCapturedImage(
      CapturedImage(
        bytes: Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xd9]),
        contentType: 'image/jpeg',
        fileName: 'backlit.jpg',
      ),
    );
    controller.updateNativeLighting(
      assessLightingSample(
        const LightingSample(
          averageLuma: 0.65,
          centerLuma: 0.28,
          shadowFraction: 0.20,
          highlightFraction: 0.24,
          contrast: 0.84,
        ),
      ),
    );
    controller.assessCapture();

    final state = container.read(mobileControllerProvider);
    expect(state.assessment?.quality, CaptureQuality.tooDark);
    expect(state.assessment?.guidance, contains('bright window'));
  });

  test('keeps model-improvement consent optional', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await _signIn(container);

    final state = container.read(mobileControllerProvider);
    expect(state.signedIn, isTrue);
    expect(state.modelImprovementConsent, isFalse);
    expect(state.requiredConsentGranted, isTrue);
  });

  test('deletion request clears the local session', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await _signIn(container);

    final controller = container.read(mobileControllerProvider.notifier);
    await controller.requestDataDeletion();

    final state = container.read(mobileControllerProvider);
    expect(state.stage, MobileStage.welcome);
    expect(state.signedIn, isFalse);
    expect(state.imageProcessingConsent, isFalse);
    expect(state.cloudProcessingConsent, isFalse);
  });

  test('saves a captured image only after an explicit request', () async {
    final gallery = _RecordingCaptureGallery();
    final container = ProviderContainer(
      overrides: [captureGalleryProvider.overrideWithValue(gallery)],
    );
    addTearDown(container.dispose);
    await _signIn(container);

    final controller = container.read(mobileControllerProvider.notifier);
    controller.startCapture();
    expect(gallery.saveCount, 0);
    controller.registerCapturedImage(
      CapturedImage(
        bytes: Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xd9]),
        contentType: 'image/jpeg',
        fileName: 'camera.jpg',
      ),
    );

    expect(gallery.saveCount, 0);
    await controller.saveCapturedImage();

    final state = container.read(mobileControllerProvider);
    expect(gallery.saveCount, 1);
    expect(state.captureSaved, isTrue);
    expect(state.notice, contains('saved to the MelaninTruth album'));
  });
}
