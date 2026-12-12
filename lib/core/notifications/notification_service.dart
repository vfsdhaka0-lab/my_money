
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();

  static final NotificationService instance =
      NotificationService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    'credit_card_payment_reminders',
    'Credit Card Payment Reminders',
    channelDescription:
        'Reminders for upcoming credit card bill payments.',
    importance: Importance.max,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  Future<void> initialize() async {
    if (_initialized) return;

    tz.initializeTimeZones();

    final timezoneInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(
      tz.getLocation(timezoneInfo.identifier),
    );

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(
      android: androidSettings,
    );

    await _notifications.initialize(
      settings: settings,
    );

    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await initialize();

    final android = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) return false;

    final granted = await android.requestNotificationsPermission();

    return granted ?? false;
  }

  Future<bool> requestExactAlarmPermission() async {
    await initialize();

    final android = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) return false;

    final granted =
        await android.requestExactAlarmsPermission();

    return granted ?? false;
  }

  Future<void> schedulePaymentReminder({
    required int id,
    required String cardName,
    required DateTime dueDate,
    required int daysBefore,
  }) async {
    await initialize();

    if (daysBefore < 0) {
      throw ArgumentError('daysBefore cannot be negative.');
    }

    final reminderDate = DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day,
    ).subtract(Duration(days: daysBefore));

    final scheduledDate = tz.TZDateTime(
      tz.local,
      reminderDate.year,
      reminderDate.month,
      reminderDate.day,
      9,
      0,
    );

    if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) {
      await cancelReminder(id);
      return;
    }

    await _notifications.zonedSchedule(
      id: id,
      title: 'Credit Card Payment Reminder',
      body: daysBefore == 0
          ? '$cardName payment is due today.'
          : '$cardName payment is due in $daysBefore days.',
      scheduledDate: scheduledDate,
      notificationDetails: const NotificationDetails(
        android: _androidDetails,
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelReminder(int id) async {
    await initialize();
    await _notifications.cancel(id: id);
  }

  Future<void> cancelCardReminders(int cardId) async {
    await cancelReminder(cardId * 10 + 1);
    await cancelReminder(cardId * 10 + 2);
    await cancelReminder(cardId * 10 + 3);
  }

  Future<void> scheduleCardReminders({
    required int cardId,
    required String cardName,
    required DateTime dueDate,
  }) async {
    await initialize();

    await cancelCardReminders(cardId);

    await schedulePaymentReminder(
      id: cardId * 10 + 1,
      cardName: cardName,
      dueDate: dueDate,
      daysBefore: 7,
    );

    await schedulePaymentReminder(
      id: cardId * 10 + 2,
      cardName: cardName,
      dueDate: dueDate,
      daysBefore: 3,
    );

    await schedulePaymentReminder(
      id: cardId * 10 + 3,
      cardName: cardName,
      dueDate: dueDate,
      daysBefore: 0,
    );
  }
}
