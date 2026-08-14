import 'dart:io';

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
  const SystemCaptureGallery();

  @override
  Future<SavedCapture> saveOriginal(CapturedImage image) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw const CaptureSaveException(
        'Saving captures is available only on Android and iOS.',
      );
    }
    if (Platform.isIOS) {
      await _requirePermission(Permission.photosAddOnly);
    }

    final fileName = captureGalleryFileName(image);
    try {
      var result = await _writeOriginal(image, fileName);

      // Scoped media storage needs no permission on current Android releases.
      // A failed first write may be an Android 9-or-earlier device, where the
      // manifest-limited legacy storage permission is still required.
      if (!result.isSuccess && Platform.isAndroid) {
        await _requirePermission(Permission.storage);
        result = await _writeOriginal(image, fileName);
      }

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

  Future<SaveResult> _writeOriginal(CapturedImage image, String fileName) {
    return SaverGallery.saveImage(
      image.bytes,
      quality: 100,
      fileName: fileName,
      albumPath: captureAlbumName,
      skipIfExists: false,
    );
  }

  Future<void> _requirePermission(Permission permission) async {
    final status = await permission.request();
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
