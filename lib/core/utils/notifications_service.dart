import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'permission_utils.dart';

class NotificationsService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'seerahpod_general_fresh',
    'Seerah Pod Alerts',
    description: 'General notifications for Seerah Pod',
    importance: Importance.high,
  );

  static Future<void> init() async {
    if (_initialized) return;
    const androidSettings = AndroidInitializationSettings('notilogo');
    const iosSettings = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(initSettings);

    final androidImpl =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(_channel);

    final iosImpl =
        _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    await iosImpl?.requestPermissions(
      alert: true,
      badge: true,
      sound: false,
    );

    _initialized = true;
    // ignore: avoid_print
    print('NotificationsService: initialized');
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    final granted = await PermissionUtils.requestNotificationsIfNeeded();
    // ignore: avoid_print
    print('NotificationsService: permission granted = $granted');
    if (!granted) return;

    final androidImpl =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    final enabled = await androidImpl?.areNotificationsEnabled();
    // ignore: avoid_print
    print('NotificationsService: notifications enabled = $enabled');
    if (enabled == false) {
      // ignore: avoid_print
      print('NotificationsService: notifications disabled in system settings');
      return;
    }

    const androidDetails = AndroidNotificationDetails(
      'seerahpod_general_fresh',
      'Seerah Pod Alerts',
      channelDescription: 'General notifications for Seerah Pod',
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.public,
      playSound: false,
      icon: 'notilogo',
      largeIcon: DrawableResourceAndroidBitmap('seerahpod_notif_large'),
      color: Color(0xFF1ED760),
    );
    const iosDetails = DarwinNotificationDetails(
      presentSound: false,
    );

    // ignore: avoid_print
    print('NotificationsService: showing notification id=$id');
    // ignore: avoid_print
    print('NotificationsService: Android small icon = notilogo');
    // ignore: avoid_print
    print('NotificationsService: Android large icon = seerahpod_notif_large');
    try {
      await _plugin.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        ),
      );
      // ignore: avoid_print
      print('NotificationsService: show() completed');
    } catch (e, stack) {
      // ignore: avoid_print
      print('NotificationsService: show() failed: $e');
      // ignore: avoid_print
      print(stack);
    }
  }
}
