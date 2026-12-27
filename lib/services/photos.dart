/// Photos are taken with the camera or chosen from the gallery, and made small
/// on the phone, the same size and quality the website stores (longest side
/// 1000 pixels), so they are quick to send over mobile data. The server
/// shrinks them again like any upload and makes the thumbnail.
library;

import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

const double _maxSide = 1000;
const int _quality = 80;

Future<Directory> _photoFolder() async {
  final folder = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos'));
  if (!folder.existsSync()) await folder.create(recursive: true);
  return folder;
}

/// The media type of a picture the server accepts, judged by its content, or
/// null for anything else. Most photos are JPEG, but a gallery picture with a
/// transparent background stays a PNG.
String? imageTypeOf(List<int> bytes) {
  bool has(List<int> signature, [int at = 0]) =>
      bytes.length >= at + signature.length &&
      [for (var i = 0; i < signature.length; i++) bytes[at + i] == signature[i]].every((same) => same);
  if (has([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (has([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (has([0x52, 0x49, 0x46, 0x46]) && has([0x57, 0x45, 0x42, 0x50], 8)) return 'image/webp';
  return null;
}

/// The chosen file is not a picture that can be used.
class UnusablePicture implements Exception {}

/// Get a photo from the camera or the gallery and keep a small copy. Returns
/// its file path, or null if the person cancelled. The gallery's own picture
/// is never changed: the picker hands over a copy.
Future<String?> pickPhoto(ImageSource source) async {
  final picture = await ImagePicker().pickImage(
    source: source,
    maxWidth: _maxSide,
    maxHeight: _maxSide,
    imageQuality: _quality,
  );
  return picture == null ? null : _keep(picture);
}

/// A photo picked just before the phone closed the app to free memory (Android
/// keeps it for the next start), or null.
Future<String?> recoverLostPhoto() async {
  final lost = await ImagePicker().retrieveLostData();
  return lost.file == null ? null : _keep(lost.file!);
}

Future<String> _keep(XFile picture) async {
  if (imageTypeOf(await File(picture.path).readAsBytes()) == null) {
    await deletePhoto(picture.path);
    throw UnusablePicture();
  }
  final kept = p.join((await _photoFolder()).path, '${const Uuid().v4()}.jpg');
  await File(picture.path).copy(kept);
  await deletePhoto(picture.path); // the picker's copy
  return kept;
}

Future<void> deletePhoto(String path) async {
  try {
    final file = File(path);
    if (file.existsSync()) await file.delete();
  } on FileSystemException {
    // Already gone.
  }
}

Future<void> deleteAllPhotos() async {
  final folder = await _photoFolder();
  if (folder.existsSync()) await folder.delete(recursive: true);
}
