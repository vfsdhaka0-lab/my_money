
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/backup/google_drive_auth.dart';
import '../core/backup/google_drive_service.dart';
import '../core/backup/backup_manager.dart';
import '../core/backup/backup_restore_service.dart';
import '../core/backup/automatic_backup_service.dart';
import '../core/notifications/notification_service.dart';
import '../shared/database_instance.dart';
import '../features/auth/login_page.dart';
import '../features/accounts/accounts_page.dart';
import '../features/transactions/transactions_page.dart';
import '../features/categories/categories_page.dart';
import '../features/dues/dues_page.dart';
import '../features/borrow_lend/borrow_lend_page.dart';
import '../features/backup/backup_page.dart';
import '../features/reports/reports_page.dart';
import '../features/calendar/financial_calendar_page.dart';
import '../features/about/about_page.dart';
import 'theme.dart';

class MyMoneyApp extends StatelessWidget {
  const MyMoneyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MyMoney',
      theme: AppTheme.lightTheme,
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _requestedUid;
  Future<void>? _preparationFuture;
  bool _hasRequested = false;

  // Ensures account database switches happen one at a time.
  Future<void> _preparationQueue = Future<void>.value();

  Future<void> _prepareUser(String? uid) async {
    // Stop the previous account's automatic backup listener.
    await AutomaticBackupService.instance.stop();

    // Cancel the previous account's credit-card reminders
    // before switching or closing its database.
    final previousUserId =
        DatabaseManager.instance.currentUserId;

    if (previousUserId != null && previousUserId != uid) {
      try {
        await NotificationService.instance
            .cancelAllCreditCardReminders();
      } catch (_) {
        // Notification cancellation must not prevent
        // account switching or signing out.
      }
    }

    if (uid == null) {
      await DatabaseManager.instance.closeDatabase();
      return;
    }

    // Open the database belonging to this Firebase account.
    await DatabaseManager.instance.switchUser(uid);

    // Do not start backup for an account that has already
    // been replaced by another signed-in account.
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }

    await AutomaticBackupService.instance.start();
  }

  Future<void> _queueUserPreparation(String? uid) {
    final operation = _preparationQueue
        .catchError((Object _) {})
        .then((_) => _prepareUser(uid));

    _preparationQueue = operation;

    return operation;
  }

  Future<void> _getPreparation(String? uid) {
    if (!_hasRequested || _requestedUid != uid) {
      _requestedUid = uid;
      _hasRequested = true;

      _preparationFuture = _queueUserPreparation(uid);
    }

    return _preparationFuture!;
  }

  void _retry() {
    setState(() {
      _hasRequested = false;
      _preparationFuture = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final user = snapshot.data;
        final uid = user?.uid;

        return FutureBuilder<void>(
          future: _getPreparation(uid),
          builder: (context, preparationSnapshot) {
            if (preparationSnapshot.connectionState ==
                ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }

            if (preparationSnapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Colors.red,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Could not prepare your MyMoney account.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${preparationSnapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _retry,
                          child: const Text('Try Again'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            if (user != null) {
              // Avoid showing a previous account while Firebase
              // is already switching to another account.
              if (FirebaseAuth.instance.currentUser?.uid != uid) {
                return const Scaffold(
                  body: Center(
                    child: CircularProgressIndicator(),
                  ),
                );
              }

              return const StartupRecoveryGate();
            }

            return const LoginPage();
          },
        );
      },
    );
  }
}

/// Checks for a cloud backup before opening the home screen.
///
/// Existing local financial data is never overwritten.
/// Automatic backup is enabled when financial data exists.
///
/// Credit-card reminders are restored from the active
/// account's database after backup recovery.
class StartupRecoveryGate extends StatefulWidget {
  const StartupRecoveryGate({super.key});

  @override
  State<StartupRecoveryGate> createState() =>
      _StartupRecoveryGateState();
}

class _StartupRecoveryGateState extends State<StartupRecoveryGate> {
  bool _isChecking = true;

  String? _message;

  bool _isCorrectAccount(String userId) {
    return FirebaseAuth.instance.currentUser?.uid == userId &&
        DatabaseManager.instance.currentUserId == userId;
  }

  Future<void> _checkForBackup() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    if (userId == null || !_isCorrectAccount(userId)) {
      if (mounted) {
        setState(() {
          _isChecking = false;
        });
      }
      return;
    }

    // Restore Google Drive backup if the local database is empty.
    try {
      final restored = await BackupRestoreService.instance
          .restoreFromGoogleDriveIfLocalDatabaseEmpty();

      if (restored) {
        _message = 'Your Google Drive backup was restored.';
      }
    } catch (error) {
      _message =
          'Automatic backup/restore could not complete: $error';
    }

    // Do not continue using a database if the active
    // Firebase account changed during recovery.
    if (!_isCorrectAccount(userId)) {
      if (mounted) {
        setState(() {
          _isChecking = false;
        });
      }
      return;
    }

    // Check whether financial data is available locally.
    try {
      final hasExistingData =
          await database.hasExistingFinancialData();

      // Automatically enable backup for an account that
      // already has financial data, including restored data.
      if (hasExistingData && _isCorrectAccount(userId)) {
        await AutomaticBackupService.instance
            .enableAutomaticBackup();
      }
    } catch (error) {
      _message ??=
          'Automatic backup could not be enabled: $error';
    }

    // Restore Android credit-card notifications.
    // This is separate from backup recovery so that a
    // backup error does not prevent notification restoration.
    if (_isCorrectAccount(userId)) {
      try {
        final reminders =
            await database.getActiveCreditCardDueDateReminders();

        // Check again before scheduling notifications.
        if (_isCorrectAccount(userId)) {
          await NotificationService.instance
              .restoreCreditCardReminders(reminders);
        }
      } catch (error) {
        _message ??=
            'Credit-card reminders could not be restored: $error';
      }
    }

    if (!mounted) return;

    setState(() {
      _isChecking = false;
    });

    if (_message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_message!),
            duration: const Duration(seconds: 5),
          ),
        );
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _checkForBackup();
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 18),
              Text(
                'Checking your MyMoney backup...',
                style: TextStyle(fontSize: 15),
              ),
            ],
          ),
        ),
      );
    }

    return const HomePage();
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldState> _scaffoldKey =
      GlobalKey<ScaffoldState>();

  int selectedIndex = 0;

  // Stores the time of the first Back press.
  DateTime? _lastBackPressed;

  // Custom notification overlay.
  OverlayEntry? _exitNotificationEntry;

  static const Color primary = Color(0xFF4FA38D);

  // Page transition animation.
  late final AnimationController _pageController;
  late final Animation<double> _pageFadeAnimation;
  late final Animation<Offset> _pageSlideAnimation;
  late final Animation<double> _pageScaleAnimation;

  @override
  void initState() {
    super.initState();

    _pageController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _pageFadeAnimation = CurvedAnimation(
      parent: _pageController,
      curve: Curves.easeInOutCubic,
    );

    _pageSlideAnimation = Tween<Offset>(
      begin: const Offset(0.055, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _pageController,
        curve: Curves.easeOutCubic,
      ),
    );

    _pageScaleAnimation = Tween<double>(
      begin: 0.985,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _pageController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Start with the first page fully visible.
    _pageController.value = 1.0;
  }

  void _animatePageTransition() {
    _pageController.forward(from: 0);
  }

  void selectPage(int index) {
    _hideExitNotification();

    if (index != selectedIndex) {
      _animatePageTransition();
    }

    setState(() {
      selectedIndex = index;
      _lastBackPressed = null;
    });

    Navigator.pop(context);
  }

  void _openDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  void _hideExitNotification() {
    final entry = _exitNotificationEntry;
    _exitNotificationEntry = null;

    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }

  void _showExitNotification() {
    _hideExitNotification();

    final overlay = Overlay.of(context);

    late final OverlayEntry entry;

    entry = OverlayEntry(
      builder: (overlayContext) {
        return Positioned(
          left: 40,
          right: 40,
          bottom: 24,
          child: SafeArea(
            top: false,
            child: _ExitNotification(
              onDismiss: () {
                if (identical(_exitNotificationEntry, entry)) {
                  _hideExitNotification();
                }
              },
            ),
          ),
        );
      },
    );

    _exitNotificationEntry = entry;
    overlay.insert(entry);
  }

  void _handleBack() {
    // Close the drawer before changing the selected page.
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _hideExitNotification();
      _lastBackPressed = null;
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }

    // Return to Accounts if another home page is selected.
    if (selectedIndex != 0) {
      _hideExitNotification();

      _animatePageTransition();

      setState(() {
        selectedIndex = 0;
        _lastBackPressed = null;
      });
      return;
    }

    // Double Back press to exit from Accounts.
    final now = DateTime.now();

    if (_lastBackPressed != null &&
        now.difference(_lastBackPressed!) <=
            const Duration(seconds: 2)) {
      _hideExitNotification();
      _lastBackPressed = null;
      SystemNavigator.pop();
      return;
    }

    // First Back press: show compact custom notification.
    _lastBackPressed = now;
    _showExitNotification();
  }

  @override
  void dispose() {
    _hideExitNotification();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pageTitles = [
      'Accounts',
      'Transactions',
      'Categories & Stores',
      'Due Management',
      'Borrow & Lend',
      'Backup & Restore',
      'Financial Reports',
      'Financial Calendar',
      'My Account',
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        _handleBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        appBar: selectedIndex == 2 ||
                selectedIndex == 4 ||
                selectedIndex == 5 ||
                selectedIndex == 6 ||
                selectedIndex == 7
            ? null
            : AppBar(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                centerTitle: true,
                elevation: 0,
                scrolledUnderElevation: 0,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(30),
                  ),
                ),
                title: Text(
                  pageTitles[selectedIndex],
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
        drawer: Drawer(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const DrawerHeader(
                decoration: BoxDecoration(
                  color: primary,
                ),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    'MyMoney',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.account_balance_wallet_outlined,
                ),
                title: const Text('Accounts'),
                selected: selectedIndex == 0,
                onTap: () => selectPage(0),
              ),
              ListTile(
                leading: const Icon(
                  Icons.receipt_long_outlined,
                ),
                title: const Text('Transactions'),
                selected: selectedIndex == 1,
                onTap: () => selectPage(1),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.category_outlined),
                title: const Text('Categories & Stores'),
                selected: selectedIndex == 2,
                onTap: () => selectPage(2),
              ),
              ListTile(
                leading: const Icon(Icons.receipt_outlined),
                title: const Text('Due Management'),
                selected: selectedIndex == 3,
                onTap: () => selectPage(3),
              ),
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text('Borrow & Lend'),
                selected: selectedIndex == 4,
                onTap: () => selectPage(4),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: const Text('Financial Reports'),
                selected: selectedIndex == 6,
                onTap: () => selectPage(6),
              ),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Financial Calendar'),
                selected: selectedIndex == 7,
                onTap: () => selectPage(7),
              ),
              ListTile(
                leading: const Icon(Icons.cloud_sync_outlined),
                title: const Text('Backup & Restore'),
                selected: selectedIndex == 5,
                onTap: () => selectPage(5),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('My Account'),
                selected: selectedIndex == 8,
                onTap: () => selectPage(8),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('About MyMoney'),
                onTap: () {
                  Navigator.pop(context);

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AboutPage(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // The IndexedStack keeps every page alive.
        // The transitions animate the visible stack without
        // recreating pages or losing their existing state.
        body: FadeTransition(
          opacity: _pageFadeAnimation,
          child: SlideTransition(
            position: _pageSlideAnimation,
            child: ScaleTransition(
              scale: _pageScaleAnimation,
              child: IndexedStack(
                index: selectedIndex,
                children: [
                  const AccountsPage(),
                  const TransactionsPage(),
                  CategoriesPage(onMenuPressed: _openDrawer),
                  const DuesPage(),
                  BorrowLendPage(onMenuPressed: _openDrawer),
                  BackupPage(onMenuPressed: _openDrawer),
                  ReportsPage(onMenuPressed: _openDrawer),
                  FinancialCalendarPage(onMenuPressed: _openDrawer),
                  const MyAccountPage(),
                ],
              ),
            ),
          ),
        ),

        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex < 2 ? selectedIndex : 0,
          onDestinationSelected: (index) {
            _hideExitNotification();

            if (index != selectedIndex) {
              _animatePageTransition();
            }

            setState(() {
              selectedIndex = index;
              _lastBackPressed = null;
            });
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Accounts',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Transactions',
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact animated Back button notification.
class _ExitNotification extends StatefulWidget {
  final VoidCallback onDismiss;

  const _ExitNotification({
    required this.onDismiss,
  });

  @override
  State<_ExitNotification> createState() =>
      _ExitNotificationState();
}

class _ExitNotificationState extends State<_ExitNotification>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 220),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _playAnimation();
  }

  Future<void> _playAnimation() async {
    await _controller.forward();

    await Future<void>.delayed(
      const Duration(milliseconds: 1530),
    );

    if (!mounted) return;

    await _controller.reverse();

    if (!mounted) return;

    widget.onDismiss();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF252525),
              borderRadius: BorderRadius.circular(40),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/mymoney_icon.png',
                  width: 32,
                  height: 32,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 10),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white30,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Press back again to exit.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MyAccountPage extends StatefulWidget {
  const MyAccountPage({super.key});

  @override
  State<MyAccountPage> createState() => _MyAccountPageState();
}

class _MyAccountPageState extends State<MyAccountPage> {
  static const Color primary = Color(0xFF4FA38D);

  bool _isResetting = false;

  Future<void> _signOut(BuildContext context) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Sign Out?'),
          content: const Text(
            'Are you sure you want to sign out of MyMoney?\n\n'
            'Your accounts, transactions and other financial '
            'records will remain saved on this device. '
            'Your Google Drive backups will not be deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: primary,
              ),
              child: const Text('Sign Out'),
            ),
          ],
        );
      },
    );

    if (shouldSignOut != true) return;

    try {
      await GoogleDriveAuth.instance.signOutFromMyMoney();
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sign out failed: $e'),
        ),
      );
    }
  }

  Future<bool> _confirmReset(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Reset All Data?',
            style: TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'This will permanently delete ALL MyMoney data '
            'for the currently signed-in account:\n\n'
            '• Accounts and balances\n'
            '• Transactions and transfers\n'
            '• Categories and stores\n'
            '• Dues and payments\n'
            '• Borrow & Lend records and payments\n'
            '• Balance adjustment history\n'
            '• Store images\n'
            '• Google Drive backup\n\n'
            'Your Google/Firebase login will remain active. '
            'Other MyMoney accounts will not be affected.\n\n'
            'This action cannot be undone. Make sure you have '
            'saved anything you want to keep.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
              child: const Text('Reset Everything'),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  Future<void> _resetAllData(BuildContext context) async {
    if (_isResetting) return;

    final shouldReset = await _confirmReset(context);

    if (!shouldReset || !context.mounted) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in before resetting data.'),
        ),
      );
      return;
    }

    final userId = user.uid;

    if (DatabaseManager.instance.currentUserId != userId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Your account database is not ready. Please try again.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _isResetting = true;
    });

    var backupLockAcquired = false;
    var automaticBackupPaused = false;
    var resetSucceeded = false;

    try {
      // Block new manual and automatic backup uploads.
      // Wait for any upload already in progress.
      backupLockAcquired = true;
      await BackupManager.instance.beginReset();

      // Stop scheduled automatic uploads and wait for
      // any automatic backup operation already running.
      await AutomaticBackupService.instance.pauseAndWait();
      automaticBackupPaused = true;

      // Delete the cloud backup before clearing local data.
      // If this fails, the local financial data is preserved.
      await GoogleDriveService.instance.deleteBackup();

      // Remember that this reset was intentional.
      // Automatic restore must not bring back old data
      // when this account restarts on this device.
      await BackupRestoreService.instance.markIntentionalReset();

      // Clear only the currently active user's database.
      await database.resetAllFinancialData();

      // Cancel this account's credit-card notifications.
      // Notification failure must not undo a successful reset.
      try {
        await NotificationService.instance
            .cancelAllCreditCardReminders();
      } catch (_) {
        // Continue with the completed data reset.
      }

      // Delete only this Firebase user's store images.
      final appDirectory =
          await getApplicationDocumentsDirectory();

      final imageDirectory = Directory(
        p.join(
          appDirectory.path,
          'store_images_$userId',
        ),
      );

      if (await imageDirectory.exists()) {
        await imageDirectory.delete(recursive: true);
      }

      resetSucceeded = true;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Reset failed. Your data was not fully reset: $error',
            ),
            duration: const Duration(seconds: 7),
          ),
        );
      }
    } finally {
      // Unlock backups before restarting automatic backup.
      if (backupLockAcquired) {
        BackupManager.instance.endReset();
      }

      // Resume automatic backup whether reset succeeded or
      // failed, so the user's existing data remains protected.
      if (automaticBackupPaused) {
        try {
          await AutomaticBackupService.instance.resumeAfterReset();
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Automatic backup could not restart: $error',
                ),
              ),
            );
          }
        }
      }

      if (mounted) {
        setState(() {
          _isResetting = false;
        });
      }
    }

    if (!context.mounted || !resetSucceeded) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'All MyMoney data and the Google Drive backup were reset. '
          'You are still signed in.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 25),
          CircleAvatar(
            radius: 55,
            backgroundColor: primary.withValues(alpha: 0.15),
            backgroundImage: user?.photoURL != null
                ? NetworkImage(user!.photoURL!)
                : null,
            child: user?.photoURL == null
                ? const Icon(
                    Icons.person,
                    size: 60,
                    color: primary,
                  )
                : null,
          ),
          const SizedBox(height: 18),
          Text(
            user?.displayName ?? 'MyMoney User',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            user?.email ?? 'No email available',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 35),
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: primary,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Google account connected',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.check_circle,
                        color: primary,
                      ),
                    ],
                  ),
                  const Divider(height: 30),
                  const Row(
                    children: [
                      Icon(
                        Icons.cloud_done_outlined,
                        color: primary,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Google Drive backup available',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),

          // Reset All Data button.
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: user == null || _isResetting
                  ? null
                  : () => _resetAllData(context),
              icon: _isResetting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.delete_forever_outlined),
              label: Text(
                _isResetting
                    ? 'Resetting Data...'
                    : 'Reset All Data',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(
                  color: Colors.red.shade400,
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 15,
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Sign Out button.
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: user == null || _isResetting
                  ? null
                  : () => _signOut(context),
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
