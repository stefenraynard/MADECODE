import 'dart:async';

import 'package:flutter/material.dart';
import '../models/reminder_model.dart';
import '../providers/database_service.dart';
import '../providers/auth_service.dart';
import '../providers/notification_service.dart';

class HomePage extends StatefulWidget {
  final List<ReminderModel> reminders;
  final VoidCallback onProfileTap;

  const HomePage({
    super.key,
    required this.reminders,
    required this.onProfileTap,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int bpm = 0;
  int spo2 = 0;
  bool emergency = false;
  bool _wasFalling = false; // track state sebelumnya
  bool _overrideBusy = false;
  StreamSubscription<Map<String, dynamic>>? _sensorSubscription;

  @override
  void initState() {
    super.initState();
    _listenSensor();
  }

  @override
  void dispose() {
    _sensorSubscription?.cancel();
    super.dispose();
  }

  void _listenSensor() {
    // Stream real-time data sensor dari Firebase RTDB
    _sensorSubscription = DatabaseService.sensorStream.listen((data) {
      if (!mounted) return;

      final bool newFall = data['fall'] as bool;

      setState(() {
        bpm = data['bpm'] as int;
        spo2 = data['spo2'] as int;
        emergency = newFall;
      });

      // Trigger notifikasi HANYA saat status berubah dari aman → jatuh
      if (newFall && !_wasFalling) {
        NotificationService.showFallAlert();
      }
      // Batalkan notifikasi saat sudah kembali aman
      if (!newFall && _wasFalling) {
        NotificationService.cancelFallAlert();
      }

      _wasFalling = newFall;
    });
  }

  Future<void> _simulateFallDetected() async {
    await _runOverrideAction(
      successMessage: 'Override fall=true dikirim ke Firebase',
      action: () async {
        await DatabaseService.setFallOverride(true);
        await NotificationService.showFallAlert();
      },
    );
  }

  Future<void> _resetFallSafe() async {
    await _runOverrideAction(
      successMessage: 'Override fall=false dikirim ke Firebase',
      action: () async {
        await DatabaseService.setFallOverride(false);
        await NotificationService.cancelFallAlert();
      },
    );
  }

  Future<void> _testMedicineReminderToWatch() async {
    final now = TimeOfDay.now();
    final reminder = widget.reminders.isNotEmpty
        ? widget.reminders.first
        : ReminderModel(
            id: 'dummy-obat',
            medicine: 'Obat dummy',
            time:
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
            days: const [],
          );

    await _runOverrideAction(
      successMessage: 'Reminder obat dikirim ke Firebase dan jam',
      action: () async {
        await DatabaseService.triggerMedicineReminderOverride(
          reminder,
          source: 'app_manual_test',
        );
        await NotificationService.showMedicineReminder(
          medicineName: reminder.medicine,
          time: reminder.time,
        );
      },
    );
  }

  Future<void> _runOverrideAction({
    required String successMessage,
    required Future<void> Function() action,
  }) async {
    if (_overrideBusy) return;

    setState(() => _overrideBusy = true);

    try {
      await action();
      if (!mounted) return;
      _showSnackBar(successMessage, const Color(0xFF43A047));
    } catch (error) {
      if (!mounted) return;
      _showSnackBar('Gagal mengirim override: $error', const Color(0xFFE53935));
    } finally {
      if (mounted) {
        setState(() => _overrideBusy = false);
      }
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Health Band',
          style: TextStyle(
            color: Color(0xFF1A1A2E),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          // Avatar profile yang bisa ditekan
          GestureDetector(
            onTap: widget.onProfileTap,
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              child: CircleAvatar(
                backgroundColor: const Color(0xFF2196F3),
                radius: 18,
                child: Text(
                  AuthService.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),

            // Greeting
            Text(
              'Halo, ${AuthService.displayName.split(' ').first} 👋',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Berikut kondisi kesehatan Anda hari ini',
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
            const SizedBox(height: 16),

            // Section label
            const Text(
              'Monitor Kesehatan',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF374151),
              ),
            ),
            const SizedBox(height: 12),

            // SpO2 & BPM Cards Row
            Row(
              children: [
                Expanded(
                  child: _buildInfoCard(
                    title: 'SpO₂',
                    value: '$spo2%',
                    icon: Icons.air,
                    iconColor: const Color(0xFF2196F3),
                    iconBg: const Color(0xFFE3F2FD),
                    subtitle: 'Oksigen Darah',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildInfoCard(
                    title: 'BPM',
                    value: '$bpm',
                    icon: Icons.favorite_rounded,
                    iconColor: const Color(0xFFE53935),
                    iconBg: const Color(0xFFFFEBEE),
                    subtitle: 'Detak Jantung',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Fall Alarm Card
            _buildFallAlarmCard(),
            const SizedBox(height: 12),
            _buildFirebaseOverrideControls(),

            const SizedBox(height: 20),

            // Reminder section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Reminder Obat',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF374151),
                  ),
                ),
                Text(
                  '${widget.reminders.length} jadwal',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            widget.reminders.isEmpty
                ? _buildEmptyReminder()
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: widget.reminders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final r = widget.reminders[index];
                      return _buildReminderCard(r);
                    },
                  ),

            const SizedBox(height: 80), // space for FAB
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF6B7280),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: iconColor, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1A2E),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _buildFallAlarmCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: emergency ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: emergency ? const Color(0xFFEF9A9A) : const Color(0xFFA5D6A7),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: emergency
                  ? const Color(0xFFFFCDD2)
                  : const Color(0xFFC8E6C9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              emergency ? Icons.warning_rounded : Icons.shield_rounded,
              color: emergency
                  ? const Color(0xFFC62828)
                  : const Color(0xFF2E7D32),
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fall Alarm',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: emergency
                        ? const Color(0xFFC62828)
                        : const Color(0xFF2E7D32),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  emergency ? 'JATUH TERDETEKSI!' : 'Aman',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: emergency
                        ? const Color(0xFFC62828)
                        : const Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: emergency
                  ? const Color(0xFFE53935)
                  : const Color(0xFF43A047),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFirebaseOverrideControls() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, color: Color(0xFF6B7280), size: 18),
              SizedBox(width: 8),
              Text(
                'Override Firebase',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF374151),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _overrideBusy ? null : _simulateFallDetected,
                icon: const Icon(Icons.warning_rounded, size: 18),
                label: const Text('Jatuh true'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE53935),
                  foregroundColor: Colors.white,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _overrideBusy ? null : _resetFallSafe,
                icon: const Icon(Icons.shield_rounded, size: 18),
                label: const Text('Reset aman'),
              ),
              OutlinedButton.icon(
                onPressed: _overrideBusy ? null : _testMedicineReminderToWatch,
                icon: const Icon(Icons.watch_rounded, size: 18),
                label: const Text('Tes obat ke jam'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReminderCard(ReminderModel r) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE3F2FD),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.medication_rounded,
              color: Color(0xFF2196F3),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.medicine,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  r.time,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          if (r.days.isNotEmpty)
            Text(
              r.days.join(', '),
              style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyReminder() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: const Column(
        children: [
          Icon(Icons.medication_outlined, size: 36, color: Color(0xFFD1D5DB)),
          SizedBox(height: 8),
          Text(
            'Belum ada reminder obat',
            style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
          ),
          SizedBox(height: 4),
          Text(
            'Tekan tombol + untuk menambahkan',
            style: TextStyle(fontSize: 12, color: Color(0xFFB0B7C3)),
          ),
        ],
      ),
    );
  }
}
