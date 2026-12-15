
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../database/app_database.dart';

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

  // =====================================
  // INITIALIZE NOTIFICATION SERVICE
  // =====================================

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

  // =====================================
  // REQUEST NOTIFICATION PERMISSION
  // =====================================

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

  // =====================================
  // NOTIFICATION ID MANAGEMENT
  // =====================================

  int _notificationId(int recordId, int reminderType) {
    return recordId * 10 + reminderType;
  }

  // =====================================
  // CANCEL ONE DUE-DATE RECORD
  // =====================================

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

  // =====================================
  // CANCEL ALL MYMONEY CREDIT CARD REMINDERS
  // =====================================

  // Only cancels notifications created by this
  // credit-card reminder system.
  //
  // Other app notifications are not affected.

  Future<void> cancelAllCreditCardReminders() async {
    await initialize();

    final pendingNotifications =
        await _notifications.pendingNotificationRequests();

    for (final notification in pendingNotifications) {
      final reminderType = notification.id % 10;

      if (reminderType == _sevenDaysReminder ||
          reminderType == _threeDaysReminder ||
          reminderType == _dueDateReminder) {
        await _notifications.cancel(
          id: notification.id,
        );
      }
    }
  }

  // =====================================
  // SCHEDULE ONE PAYMENT REMINDER
  // =====================================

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

    // Do not schedule reminders for dates that
    // have already passed.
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

  // =====================================
  // SCHEDULE ALL REMINDERS FOR ONE RECORD
  // =====================================

  Future<void> scheduleDueDateRecord({
    required int recordId,
    required String cardName,
    required DateTime dueDate,
    required bool remind7DaysBefore,
    required bool remind3DaysBefore,
    required bool remindOnDueDate,
  }) async {
    await initialize();

    // Remove previous reminders before rebuilding.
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

  // =====================================
  // RESTORE REMINDERS FROM DATABASE
  // =====================================

  // Called after app startup and Google Drive
  // backup recovery.

  Future<void> restoreCreditCardReminders(
    List<CreditCardDueDateReminder> reminders,
  ) async {
    await initialize();

    // Remove previous MyMoney credit-card reminders.
    await cancelAllCreditCardReminders();

    // Rebuild reminders using the current user's database.
    for (final reminder in reminders) {
      final dueDate = reminder.dueDate;

      await scheduleDueDateRecord(
        recordId: dueDate.id,
        cardName: reminder.cardName,
        dueDate: dueDate.paymentDueDate,
        remind7DaysBefore: dueDate.remind7DaysBefore,
        remind3DaysBefore: dueDate.remind3DaysBefore,
        remindOnDueDate: dueDate.remindOnDueDate,
      );
    }
  }
}
