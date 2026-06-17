import 'dart:async';

import 'package:flutter/material.dart';
import 'screens/home_page.dart';
import 'screens/history_page.dart';
import 'screens/add_reminder_page.dart';
import 'models/reminder_model.dart';
import 'providers/database_service.dart';
import 'providers/auth_service.dart';
import 'providers/notification_service.dart';
import 'screens/register_page.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  List<ReminderModel> reminders = [];
  StreamSubscription<List<String>>? _pairedDevicesSubscription;
  StreamSubscription<List<ReminderModel>>? _remindersSubscription;
  Timer? _medicineBridgeTimer;
  final Set<String> _sentWatchReminderKeys = {};
  List<String> pairedDevices = [];
  String? selectedDeviceId;

  @override
  void initState() {
    super.initState();
    _listenPairedDevices();
  }

  @override
  void dispose() {
    _pairedDevicesSubscription?.cancel();
    _remindersSubscription?.cancel();
    _medicineBridgeTimer?.cancel();
    super.dispose();
  }

  void _listenPairedDevices() {
    _pairedDevicesSubscription = DatabaseService.pairedDevicesStream.listen((devices) {
      if (mounted) {
        setState(() {
          pairedDevices = devices;
          if (selectedDeviceId == null || !devices.contains(selectedDeviceId)) {
            selectedDeviceId = devices.isNotEmpty ? devices.first : null;
          }
        });
        _updateSubscriptions();
      }
    });
  }

  void _onDeviceChanged(String? newDeviceId) {
    if (selectedDeviceId == newDeviceId) return;
    setState(() {
      selectedDeviceId = newDeviceId;
    });
    _updateSubscriptions();
  }

  void _updateSubscriptions() {
    _remindersSubscription?.cancel();
    _remindersSubscription = null;
    _medicineBridgeTimer?.cancel();
    _medicineBridgeTimer = null;

    final deviceId = selectedDeviceId;
    if (deviceId == null) {
      setState(() {
        reminders = [];
      });
      return;
    }

    _remindersSubscription = DatabaseService.remindersStream(deviceId).listen((data) {
      if (mounted) {
        setState(() => reminders = data);
        unawaited(
          NotificationService.syncMedicineReminders(data).catchError((error) {
            debugPrint('Gagal sinkron reminder notifikasi: $error');
          }),
        );
        unawaited(
          DatabaseService.syncMedicineScheduleForWatch(deviceId, data).catchError((
            error,
          ) {
            debugPrint('Gagal sinkron jadwal obat ke jam: $error');
          }),
        );
      }
    });

    _startMedicineReminderBridge();
  }

  void _startMedicineReminderBridge() {
    if (selectedDeviceId == null) return;
    _medicineBridgeTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _sendDueMedicineRemindersToWatch();
    });
  }

  void _sendDueMedicineRemindersToWatch() {
    final deviceId = selectedDeviceId;
    if (deviceId == null || reminders.isEmpty) return;

    final now = DateTime.now();
    final currentMinuteKey = _minuteKey(now);

    for (final reminder in reminders) {
      if (!_isReminderDueNow(reminder, now)) continue;

      final sentKey = [
        deviceId,
        reminder.id,
        reminder.medicine,
        reminder.time,
        currentMinuteKey,
      ].join('|');

      if (_sentWatchReminderKeys.contains(sentKey)) continue;

      _sentWatchReminderKeys.add(sentKey);
      unawaited(
        DatabaseService.triggerMedicineReminderOverride(
          deviceId,
          reminder,
          source: 'app_bridge',
        ).catchError((error) {
          debugPrint('Gagal kirim reminder obat ke jam: $error');
        }),
      );
    }

    if (_sentWatchReminderKeys.length > 80) {
      _sentWatchReminderKeys.removeWhere(
        (key) => !key.endsWith(currentMinuteKey),
      );
    }
  }

  bool _isReminderDueNow(ReminderModel reminder, DateTime now) {
    final parsedTime = _parseReminderTime(reminder.time);
    if (parsedTime == null) return false;

    final isRightTime =
        parsedTime.$1 == now.hour && parsedTime.$2 == now.minute;
    if (!isRightTime) return false;

    if (reminder.days.isEmpty) return true;

    final today = _dayLabel(now.weekday);
    return reminder.days.any((day) => day.trim().toLowerCase() == today);
  }

  (int, int)? _parseReminderTime(String time) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time.trim());
    if (match == null) return null;

    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);

    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;

    return (hour, minute);
  }

  String _dayLabel(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'sen';
      case DateTime.tuesday:
        return 'sel';
      case DateTime.wednesday:
        return 'rab';
      case DateTime.thursday:
        return 'kam';
      case DateTime.friday:
        return 'jum';
      case DateTime.saturday:
        return 'sab';
      case DateTime.sunday:
        return 'min';
      default:
        return '';
    }
  }

  String _minuteKey(DateTime value) {
    return [
      value.year.toString().padLeft(4, '0'),
      value.month.toString().padLeft(2, '0'),
      value.day.toString().padLeft(2, '0'),
      value.hour.toString().padLeft(2, '0'),
      value.minute.toString().padLeft(2, '0'),
    ].join();
  }

  void _openAddReminder() {
    if (selectedDeviceId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddReminderPage(deviceId: selectedDeviceId!),
      ),
    );
    // Tidak perlu load manual, stream sudah otomatis update
  }

  /// Tampilkan profile bottom sheet
  void _showProfileMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ProfileMenu(
        onAddAccount: () {
          Navigator.pop(ctx);
          _addAccount();
        },
        onSwitchAccount: () {
          Navigator.pop(ctx);
          _switchAccount();
        },
        onLogout: () {
          Navigator.pop(ctx);
          _logout();
        },
      ),
    );
  }

  /// Tambah akun baru (logout dulu, lalu ke register)
  void _addAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Tambah Akun'),
        content: const Text(
          'Anda akan keluar dari akun saat ini dan diarahkan ke halaman pendaftaran akun baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AuthService.signOut();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const RegisterPage()),
        );
      }
    }
  }

  /// Ganti akun (logout, lalu ke login)
  void _switchAccount() async {
    await AuthService.signOut();
    // AuthGate akan otomatis navigasi ke LoginPage
  }

  /// Logout
  void _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Keluar'),
        content: const Text('Apakah Anda yakin ingin keluar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AuthService.signOut();
      // AuthGate akan otomatis navigasi ke LoginPage
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        reminders: reminders,
        selectedDeviceId: selectedDeviceId,
        pairedDevices: pairedDevices,
        onDeviceChanged: _onDeviceChanged,
        onProfileTap: _showProfileMenu,
      ),
      HistoryScreen(deviceId: selectedDeviceId),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: pages[_currentIndex],
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        elevation: 8,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: SizedBox(
          height: 60,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // Home
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _currentIndex = 0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.home_rounded,
                        color: _currentIndex == 0
                            ? const Color(0xFF2196F3)
                            : const Color(0xFF9CA3AF),
                        size: 26,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Home',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _currentIndex == 0
                              ? const Color(0xFF2196F3)
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Space for FAB
              const Expanded(child: SizedBox()),

              // History
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _currentIndex = 1),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history_rounded,
                        color: _currentIndex == 1
                            ? const Color(0xFF2196F3)
                            : const Color(0xFF9CA3AF),
                        size: 26,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'History',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _currentIndex == 1
                              ? const Color(0xFF2196F3)
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: selectedDeviceId != null
          ? FloatingActionButton(
              onPressed: _openAddReminder,
              backgroundColor: const Color(0xFF2196F3),
              foregroundColor: Colors.white,
              elevation: 4,
              child: const Icon(Icons.add, size: 28),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }
}

// ─── Profile Menu Bottom Sheet ────────────────────────────────────────────────

class _ProfileMenu extends StatelessWidget {
  final VoidCallback onAddAccount;
  final VoidCallback onSwitchAccount;
  final VoidCallback onLogout;

  const _ProfileMenu({
    required this.onAddAccount,
    required this.onSwitchAccount,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE5E7EB),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // User info
          Row(
            children: [
              // Avatar
              CircleAvatar(
                radius: 28,
                backgroundColor: const Color(0xFF2196F3),
                child: Text(
                  AuthService.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AuthService.displayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AuthService.email,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          const Divider(color: Color(0xFFF3F4F6)),
          const SizedBox(height: 8),

          // Menu items
          _MenuItem(
            icon: Icons.swap_horiz_rounded,
            color: const Color(0xFF2196F3),
            label: 'Ganti Akun',
            subtitle: 'Masuk dengan akun lain',
            onTap: onSwitchAccount,
          ),
          const SizedBox(height: 4),
          _MenuItem(
            icon: Icons.person_add_rounded,
            color: const Color(0xFF43A047),
            label: 'Tambah Akun',
            subtitle: 'Daftarkan akun baru',
            onTap: onAddAccount,
          ),
          const SizedBox(height: 4),
          _MenuItem(
            icon: Icons.logout_rounded,
            color: const Color(0xFFE53935),
            label: 'Keluar',
            subtitle: 'Logout dari akun ini',
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
            const Spacer(),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: Color(0xFFD1D5DB),
            ),
          ],
        ),
      ),
    );
  }
}
