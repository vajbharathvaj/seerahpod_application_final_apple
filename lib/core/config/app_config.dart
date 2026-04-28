import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  static String get apiBaseUrl {
    final fromEnv = dotenv.env['API_BASE_URL']?.trim() ?? '';
    if (fromEnv.isNotEmpty) {
      return fromEnv;
    }
    return 'https://seerahpod.com';
  }

  static String get googleServerClientId {
    return (dotenv.env['GOOGLE_SERVER_CLIENT_ID'] ?? '').trim();
  }
}
