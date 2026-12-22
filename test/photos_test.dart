import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/services/photos.dart';

void main() {
  test('names a picture by its content, whatever the file is called', () {
    expect(imageTypeOf([0xFF, 0xD8, 0xFF, 0xE0, 0]), 'image/jpeg');
    expect(imageTypeOf([0x89, 0x50, 0x4E, 0x47, 0x0D]), 'image/png');
    expect(imageTypeOf('RIFF1234WEBPVP8 '.codeUnits), 'image/webp');
  });

  test('refuses files the server would not accept', () {
    expect(imageTypeOf([]), isNull);
    expect(imageTypeOf([0xFF, 0xD8]), isNull);
    expect(imageTypeOf('RIFF1234WAVE'.codeUnits), isNull);
    expect(imageTypeOf('<svg xmlns='.codeUnits), isNull);
  });
}
