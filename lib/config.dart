/// The LHMIS server. Override while developing, for example
/// `flutter run --dart-define=API_URL=http://10.0.2.2:8000` (the emulator's
/// name for this PC).
const String apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://lhmis.fastapicloud.dev');

const String appVersion = '1.0.1';
