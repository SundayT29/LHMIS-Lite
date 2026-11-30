/// Photos are taken with the camera and made small on the phone, the same size
/// and quality the website stores (longest side 1000 pixels, JPEG), so they
/// are quick to send over mobile data. The server shrinks them again like any
/// upload and makes the thumbnail.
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

/// Take a photo and keep a small copy. Returns its file path, or null if the
/// person cancelled.
Future<String?> takePhoto() async {
  final picture = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: _maxSide,
    maxHeight: _maxSide,
    imageQuality: _quality,
  );
  if (picture == null) return null;
  final kept = p.join((await _photoFolder()).path, '${const Uuid().v4()}.jpg');
  await File(picture.path).copy(kept);
  await deletePhoto(picture.path); // the camera's copy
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
