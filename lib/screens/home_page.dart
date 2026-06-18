import 'dart:async';

import 'package:flutter/material.dart';
import '../models/reminder_model.dart';
import '../providers/database_service.dart';
import '../providers/auth_service.dart';
import '../providers/notification_service.dart';

class HomePage extends StatefulWidget {
  final List<ReminderModel> reminders;
  final VoidCallback onProfileTap;
  final String? selectedDeviceId;
  final List<String> pairedDevices;
  final ValueChanged<String?> onDeviceChanged;

  const HomePage({
    super.key,
    required this.reminders,
    required this.onProfileTap,
    required this.selectedDeviceId,
    required this.pairedDevices,
    required this.onDeviceChanged,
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
  double accelX = 0.0;
  double accelY = 0.0;
  double accelZ = 0.0;
  double accelMagnitude = 1.0;
  double gyroX = 0.0;
  double gyroY = 0.0;
  double gyroZ = 0.0;
  StreamSubscription<Map<String, dynamic>>? _sensorSubscription;

  @override
  void initState() {
    super.initState();
    if (widget.selectedDeviceId != null) {
      _listenSensor();
    }
  }

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDeviceId != widget.selectedDeviceId) {
      _sensorSubscription?.cancel();
      _sensorSubscription = null;
      if (widget.selectedDeviceId != null) {
        _listenSensor();
      } else {
        setState(() {
          bpm = 0;
          spo2 = 0;
          emergency = false;
          _wasFalling = false;
          accelX = 0.0;
          accelY = 0.0;
          accelZ = 0.0;
          accelMagnitude = 1.0;
          gyroX = 0.0;
          gyroY = 0.0;
          gyroZ = 0.0;
        });
      }
    }
  }

  @override
  void dispose() {
    _sensorSubscription?.cancel();
    super.dispose();
  }

  void _listenSensor() {
    final deviceId = widget.selectedDeviceId;
    if (deviceId == null) return;

    _sensorSubscription = DatabaseService.sensorStream(deviceId).listen((data) {
      if (!mounted) return;

      final bool newFall = data['fall'] as bool;

      setState(() {
        bpm = data['bpm'] as int;
        spo2 = data['spo2'] as int;
        emergency = newFall;
        accelX = (data['accel_x'] ?? 0.0) as double;
        accelY = (data['accel_y'] ?? 0.0) as double;
        accelZ = (data['accel_z'] ?? 0.0) as double;
        accelMagnitude = (data['accel_magnitude'] ?? 1.0) as double;
        gyroX = (data['gyro_x'] ?? 0.0) as double;
        gyroY = (data['gyro_y'] ?? 0.0) as double;
        gyroZ = (data['gyro_z'] ?? 0.0) as double;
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
    final deviceId = widget.selectedDeviceId;
    if (deviceId == null) return;

    await _runOverrideAction(
      successMessage: 'Override fall=true dikirim ke Firebase',
      action: () async {
        await DatabaseService.setFallOverride(deviceId, true);
        await NotificationService.showFallAlert();
      },
    );
  }

  Future<void> _resetFallSafe() async {
    final deviceId = widget.selectedDeviceId;
    if (deviceId == null) return;

    await _runOverrideAction(
      successMessage: 'Override fall=false dikirim ke Firebase',
      action: () async {
        await DatabaseService.setFallOverride(deviceId, false);
        await NotificationService.cancelFallAlert();
      },
    );
  }

  Future<void> _testMedicineReminderToWatch() async {
    final deviceId = widget.selectedDeviceId;
    if (deviceId == null) return;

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
          deviceId,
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

  void _showPairNewDeviceDialog(BuildContext context) {
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final TextEditingController controller = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Hubungkan Perangkat Baru'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Masukkan 6-karakter kode pairing Health Band baru Anda.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: controller,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'ABCDEF',
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 6,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Masukkan kode pairing';
                        }
                        if (value.trim().length != 6) {
                          return 'Kode pairing harus 6 karakter';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (formKey.currentState!.validate()) {
                            setDialogState(() => isSubmitting = true);
                            try {
                              final success = await DatabaseService.pairDevice(
                                controller.text,
                              );
                              if (!context.mounted) return;
                              Navigator.pop(context);
                              if (success) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Perangkat berhasil terhubung!'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Perangkat tidak ditemukan atau sudah dimiliki pengguna lain.'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (!context.mounted) return;
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal menghubungkan perangkat: $e'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Hubungkan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmUnpair(BuildContext context, String deviceId) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Putuskan Perangkat'),
          content: Text(
            'Apakah Anda yakin ingin memutuskan perangkat "$deviceId"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await DatabaseService.unpairDevice(deviceId);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Perangkat berhasil diputuskan.'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Gagal memutuskan perangkat: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Putuskan'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOnboardingPairingUI() {
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final TextEditingController controller = TextEditingController();
    bool isSubmitting = false;

    return StatefulBuilder(
      builder: (context, setDialogState) {
        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Text(
              'Hubungkan Perangkat',
              style: TextStyle(
                color: Color(0xFF1A1A2E),
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
            actions: [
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
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.watch_rounded,
                      size: 100,
                      color: Color(0xFF2196F3),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Hubungkan Health Band Anda',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Masukkan 6-karakter kode pairing yang ditampilkan pada layar jam tangan Anda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: controller,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                      ),
                      decoration: InputDecoration(
                        hintText: 'ABCDEF',
                        hintStyle: TextStyle(
                          color: Colors.grey.shade400,
                          letterSpacing: 4,
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 16),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF2196F3), width: 2),
                        ),
                      ),
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 6,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Masukkan kode pairing';
                        }
                        if (value.trim().length != 6) {
                          return 'Kode pairing harus 6 karakter';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2196F3),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                if (formKey.currentState!.validate()) {
                                  setDialogState(() => isSubmitting = true);
                                  try {
                                    final success = await DatabaseService.pairDevice(
                                      controller.text,
                                    );
                                    if (!context.mounted) return;
                                    if (success) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Perangkat berhasil terhubung!'),
                                          backgroundColor: Colors.green,
                                        ),
                                      );
                                    } else {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Perangkat tidak ditemukan atau sudah dimiliki pengguna lain.'),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Gagal menghubungkan perangkat: $e'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  } finally {
                                    if (context.mounted) {
                                      setDialogState(() => isSubmitting = false);
                                    }
                                  }
                                }
                              },
                        child: isSubmitting
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Text(
                                'Hubungkan',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.selectedDeviceId == null) {
      return _buildOnboardingPairingUI();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: widget.selectedDeviceId,
            items: widget.pairedDevices.map((id) {
              return DropdownMenuItem<String>(
                value: id,
                child: Text(
                  id,
                  style: const TextStyle(
                    color: Color(0xFF1A1A2E),
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              );
            }).toList(),
            onChanged: (newId) {
              widget.onDeviceChanged(newId);
            },
            icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF1A1A2E)),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_link_rounded, color: Colors.blue),
            tooltip: 'Hubungkan Perangkat Baru',
            onPressed: () => _showPairNewDeviceDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.link_off_rounded, color: Colors.red),
            tooltip: 'Putuskan Perangkat',
            onPressed: () => _confirmUnpair(context, widget.selectedDeviceId!),
          ),
          // Avatar profile yang bisa ditekan
          GestureDetector(
            onTap: widget.onProfileTap,
            child: Container(
              margin: const EdgeInsets.only(right: 16, left: 8),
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
            _buildIMUDiagnosticCard(),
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

  Widget _buildIMUDiagnosticCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE7F6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.sensors_rounded,
                  color: Color(0xFF673AB7),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Sensor Diagnostik (BMI160)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1A1A2E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Akselerometer (g)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'X: ${accelX.toStringAsFixed(3)}\nY: ${accelY.toStringAsFixed(3)}\nZ: ${accelZ.toStringAsFixed(3)}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Color(0xFF1A1A2E),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Total: ${accelMagnitude.toStringAsFixed(3)}g',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF673AB7),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 90,
                color: const Color(0xFFE5E7EB),
                margin: const EdgeInsets.symmetric(horizontal: 16),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Giroskop (dps)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'X: ${gyroX.toStringAsFixed(2)}\nY: ${gyroY.toStringAsFixed(2)}\nZ: ${gyroZ.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Color(0xFF1A1A2E),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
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
