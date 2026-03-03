import 'dart:io' show Platform;

class ApiConfig {
  // Use 10.0.2.2 for Android Emulator connecting to host localhost.
  // Use 127.0.0.1 for iOS simulator.
  static String get baseUrl {
    try {
      if (Platform.isAndroid) {
        // Physical device requires the laptop's actual Wi-Fi IP instead of 10.0.2.2 (which only works for emulators)
        return 'http://10.185.130.145:5027/api'; 
      } else {
        return 'http://10.185.130.145:5027/api';
      }
    } catch (e) {
      return 'http://10.185.130.145:5027/api';
    }
  }
}
