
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

  static const int _sevenDaysReminder = 1;
  static const int _threeDaysReminder = 2;
  static const int _dueDateReminder = 3;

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

    final timezoneInfo =
        await FlutterTimezone.getLocalTimezone();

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

    final granted =
        await android.requestNotificationsPermission();

    return granted ?? false;
  }

  // Each due-date record has three independent notification IDs.
  // IDs are based on the database record ID, not the card ID.
  int _notificationId(int recordId, int reminderType) {
    return recordId * 10 + reminderType;
  }

  Future<void> cancelDueDateReminders(int recordId) async {
    await initialize();

    for (var type = _sevenDaysReminder;
        type <= _dueDateReminder;
        type++) {
      await _notifications.cancel(
        id: _notificationId(recordId, type),
      );
    }
  }

  Future<void> schedulePaymentReminder({
    required int id,
    required String cardName,
    required DateTime dueDate,
    required int daysBefore,
  }) async {
    await initialize();

    if (daysBefore < 0) {
      throw ArgumentError(
        'daysBefore cannot be negative.',
      );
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

    if (!scheduledDate.isAfter(
      tz.TZDateTime.now(tz.local),
    )) {
      await _notifications.cancel(id: id);
      return;
    }

    final body = daysBefore == 0
        ? '$cardName payment is due today.'
        : '$cardName payment is due in $daysBefore days.';

    await _notifications.zonedSchedule(
      id: id,
      title: 'Credit Card Payment Reminder',
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: const NotificationDetails(
        android: _androidDetails,
      ),
      androidScheduleMode:
          AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> scheduleDueDateRecord({
    required int recordId,
    required String cardName,
    required DateTime dueDate,
    required bool remind7DaysBefore,
    required bool remind3DaysBefore,
    required bool remindOnDueDate,
  }) async {
    await initialize();

    // Remove old schedules first so editing never leaves
    // outdated reminders behind.
    await cancelDueDateReminders(recordId);

    if (remind7DaysBefore) {
      await schedulePaymentReminder(
        id: _notificationId(
          recordId,
          _sevenDaysReminder,
        ),
        cardName: cardName,
        dueDate: dueDate,
        daysBefore: 7,
      );
    }

    if (remind3DaysBefore) {
      await schedulePaymentReminder(
        id: _notificationId(
          recordId,
          _threeDaysReminder,
        ),
        cardName: cardName,
        dueDate: dueDate,
        daysBefore: 3,
      );
    }

    if (remindOnDueDate) {
      await schedulePaymentReminder(
        id: _notificationId(
          recordId,
          _dueDateReminder,
        ),
        cardName: cardName,
        dueDate: dueDate,
        daysBefore: 0,
      );
    }
  }
}
