import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class PermissionUtils {
  static Future<bool> requestNotificationsIfNeeded() async {
    if (!Platform.isAndroid) return true;
    final status = await Permission.notification.status;
    // Debug log
    // ignore: avoid_print
    print('Permission status before request: $status');
    if (status.isDenied || status.isRestricted) {
      final result = await Permission.notification.request();
      // ignore: avoid_print
      print('Permission request result: $result');
      return result.isGranted;
    }
    return status.isGranted;
  }
}
