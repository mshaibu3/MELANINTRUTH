import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:saver_gallery/saver_gallery.dart';

import 'capture.dart';

const captureAlbumName = 'MelaninTruth';

class CaptureSaveException implements Exception {
  const CaptureSaveException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SavedCapture {
  const SavedCapture({required this.fileName, this.platformUri});

  final String fileName;
  final String? platformUri;
}

abstract interface class CaptureGallery {
  Future<SavedCapture> saveOriginal(CapturedImage image);
}

/// Production gallery writer. Saving is always initiated by an explicit user
/// action and writes the captured bytes at maximum quality without applying
/// colour correction, smoothing, resizing, or any other appearance change.
class SystemCaptureGallery implements CaptureGallery {
  SystemCaptureGallery({DeviceInfoPlugin? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _deviceInfo;

  @override
  Future<SavedCapture> saveOriginal(CapturedImage image) async {
    await _requirePermission();
    final fileName = captureGalleryFileName(image);
    try {
      final result = await SaverGallery.saveImage(
        image.bytes,
        quality: 100,
        fileName: fileName,
        albumPath: captureAlbumName,
        skipIfExists: false,
      );
      if (!result.isSuccess) {
        throw CaptureSaveException(
          result.errorMessage ??
              'The phone did not confirm that the picture was saved.',
        );
      }
      return SavedCapture(fileName: fileName, platformUri: result.savedUri);
    } on CaptureSaveException {
      rethrow;
    } on Object {
      throw const CaptureSaveException(
        'The picture could not be saved. Check Photos permission and available storage, then try again.',
      );
    }
  }

  Future<void> _requirePermission() async {
    PermissionStatus status;
    if (Platform.isAndroid) {
      final sdk = (await _deviceInfo.androidInfo).version.sdkInt;
      if (sdk >= 29) return;
      status = await Permission.storage.request();
    } else if (Platform.isIOS) {
      status = await Permission.photosAddOnly.request();
    } else {
      throw const CaptureSaveException(
        'Saving captures is available only on Android and iOS.',
      );
    }

    if (status.isGranted || status.isLimited) return;
    if (status.isPermanentlyDenied || status.isRestricted) {
      throw const CaptureSaveException(
        'Photos permission is disabled. Enable it in the phone settings, then try again.',
      );
    }
    throw const CaptureSaveException(
      'Photos permission is required only when you choose to save a capture.',
    );
  }
}

class UnavailableCaptureGallery implements CaptureGallery {
  const UnavailableCaptureGallery();

  @override
  Future<SavedCapture> saveOriginal(CapturedImage image) {
    throw const CaptureSaveException(
      'Saving to the phone gallery is unavailable in preview mode.',
    );
  }
}

String captureGalleryFileName(CapturedImage image) {
  final capturedAt = image.metadata?.capturedAt ?? DateTime.now().toUtc();
  final stamp = capturedAt
      .toUtc()
      .toIso8601String()
      .replaceAll(RegExp(r'[-:]'), '')
      .replaceAll('.', '_');
  final extension = image.contentType == 'image/png' ? 'png' : 'jpg';
  return 'MelaninTruth_$stamp.$extension';
}
