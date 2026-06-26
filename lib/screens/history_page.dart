import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/database_service.dart';

class HistoryScreen extends StatelessWidget {
  final String? deviceId;
  const HistoryScreen({super.key, required this.deviceId});

  List<Map<String, dynamic>> _get5MinuteAverages(List<Map<String, dynamic>> rawData) {
    if (rawData.isEmpty) return [];

    final groups = <DateTime, List<Map<String, dynamic>>>{};
    for (final entry in rawData) {
      try {
        final tsStr = entry['timestamp']?.toString();
        if (tsStr == null) continue;
        final dt = DateTime.parse(tsStr);
        final key = DateTime(dt.year, dt.month, dt.day, dt.hour, (dt.minute / 5).floor() * 5);
        groups.putIfAbsent(key, () => []).add(entry);
      } catch (_) {}
    }

    final result = <Map<String, dynamic>>[];
    groups.forEach((timeKey, entries) {
      final bpms = entries.map((e) => e['bpm'] as int).where((b) => b > 0).toList();
      final spo2s = entries.map((e) => e['spo2'] as int).where((s) => s > 0).toList();
      final hasFall = entries.any((e) => e['fall'] == true);

      final avgBpm = bpms.isEmpty ? 0 : (bpms.reduce((a, b) => a + b) / bpms.length).round();
      final avgSpo2 = spo2s.isEmpty ? 0 : (spo2s.reduce((a, b) => a + b) / spo2s.length).round();

      result.add({
        'timestamp': timeKey.toIso8601String(),
        'bpm': avgBpm,
        'spo2': avgSpo2,
        'fall': hasFall,
      });
    });

    result.sort((a, b) => a['timestamp'].compareTo(b['timestamp']));
    return result;
  }

  List<Map<String, dynamic>> _getHourlyAverages(List<Map<String, dynamic>> rawData) {
    if (rawData.isEmpty) return [];

    final groups = <DateTime, List<Map<String, dynamic>>>{};
    for (final entry in rawData) {
      try {
        final tsStr = entry['timestamp']?.toString();
        if (tsStr == null) continue;
        final dt = DateTime.parse(tsStr);
        final key = DateTime(dt.year, dt.month, dt.day, dt.hour, 0);
        groups.putIfAbsent(key, () => []).add(entry);
      } catch (_) {}
    }

    final result = <Map<String, dynamic>>[];
    groups.forEach((timeKey, entries) {
      final bpms = entries.map((e) => e['bpm'] as int).where((b) => b > 0).toList();
      final spo2s = entries.map((e) => e['spo2'] as int).where((s) => s > 0).toList();
      final hasFall = entries.any((e) => e['fall'] == true);

      final avgBpm = bpms.isEmpty ? 0 : (bpms.reduce((a, b) => a + b) / bpms.length).round();
      final minBpm = bpms.isEmpty ? 0 : bpms.reduce((a, b) => a < b ? a : b);
      final maxBpm = bpms.isEmpty ? 0 : bpms.reduce((a, b) => a > b ? a : b);

      final avgSpo2 = spo2s.isEmpty ? 0 : (spo2s.reduce((a, b) => a + b) / spo2s.length).round();
      final minSpo2 = spo2s.isEmpty ? 0 : spo2s.reduce((a, b) => a < b ? a : b);
      final maxSpo2 = spo2s.isEmpty ? 0 : spo2s.reduce((a, b) => a > b ? a : b);

      result.add({
        'timestamp': timeKey.toIso8601String(),
        'avgBpm': avgBpm,
        'minBpm': minBpm,
        'maxBpm': maxBpm,
        'avgSpo2': avgSpo2,
        'minSpo2': minSpo2,
        'maxSpo2': maxSpo2,
        'fall': hasFall,
      });
    });

    result.sort((a, b) => b['timestamp'].compareTo(a['timestamp']));
    return result;
  }


  String _formatTimestamp(dynamic ts) {
    if (ts == null) return '--:--';
    final str = ts.toString();
    if (str.isEmpty) return '--:--';

    try {
      final dt = DateTime.parse(str);
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {}

    if (str.contains('T')) {
      final parts = str.split('T');
      if (parts.length > 1) {
        final timePart = parts[1];
        final timeParts = timePart.split(':');
        if (timeParts.length >= 2) {
          return '${timeParts[0]}:${timeParts[1]}';
        }
      }
    }

    final ms = int.tryParse(str);
    if (ms != null) {
      try {
        final dt = DateTime.fromMillisecondsSinceEpoch(ms);
        return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    if (str.length >= 5) {
      return str.substring(0, 5);
    }

    return str;
  }

  String _formatFullTimestamp(dynamic ts) {
    if (ts == null) return '--:--';
    final str = ts.toString();
    if (str.isEmpty) return '--:--';

    try {
      final dt = DateTime.parse(str);
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {}

    final ms = int.tryParse(str);
    if (ms != null) {
      try {
        final dt = DateTime.fromMillisecondsSinceEpoch(ms);
        return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return str;
  }

  @override
  Widget build(BuildContext context) {
    if (deviceId == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'Riwayat Data',
            style: TextStyle(
              color: Color(0xFF1A1A2E),
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.history_toggle_off_rounded,
                  size: 80,
                  color: Colors.grey,
                ),
                SizedBox(height: 16),
                Text(
                  'Silakan hubungkan perangkat terlebih dahulu untuk melihat riwayat.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseService.historyStream(deviceId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: const Color(0xFFF5F7FA),
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              title: const Text(
                'Riwayat Data',
                style: TextStyle(
                  color: Color(0xFF1A1A2E),
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ),
            body: const Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final nowTime = DateTime.now();
        final cutoff = nowTime.subtract(const Duration(hours: 24));
        final List<Map<String, dynamic>> rawHistory = snapshot.data ?? [];
        final List<Map<String, dynamic>> historyData = rawHistory.where((d) {
          try {
            final ts = DateTime.parse(d['timestamp'].toString());
            return ts.isAfter(cutoff);
          } catch (_) {
            return true;
          }
        }).toList();

        int minBpm = 0;
        int maxBpm = 0;
        int avgBpm = 0;

        if (historyData.isNotEmpty) {
          final bpms = historyData
              .map((d) => d['bpm'] as int)
              .where((b) => b > 0)
              .toList();
          if (bpms.isNotEmpty) {
            minBpm = bpms.reduce((a, b) => a < b ? a : b);
            maxBpm = bpms.reduce((a, b) => a > b ? a : b);
            avgBpm = (bpms.reduce((a, b) => a + b) / bpms.length).round();
          }
        }

        final grouped5Min = _get5MinuteAverages(historyData);
        final chartData = grouped5Min.length > 10
            ? grouped5Min.sublist(grouped5Min.length - 10)
            : grouped5Min;
        final hourlyData = _getHourlyAverages(historyData);

        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Text(
              'Riwayat Data',
              style: TextStyle(
                color: Color(0xFF1A1A2E),
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
          body: historyData.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.show_chart_rounded,
                          size: 80,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Belum ada riwayat data sensor untuk perangkat ini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Summary cards
                      Row(
                        children: [
                          Expanded(
                            child: _buildSummaryCard(
                              label: 'BPM Min',
                              value: '$minBpm',
                              icon: Icons.arrow_downward_rounded,
                              color: const Color(0xFF2196F3),
                              bg: const Color(0xFFE3F2FD),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildSummaryCard(
                              label: 'BPM Max',
                              value: '$maxBpm',
                              icon: Icons.arrow_upward_rounded,
                              color: const Color(0xFFE53935),
                              bg: const Color(0xFFFFEBEE),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildSummaryCard(
                              label: 'Rata-rata',
                              value: '$avgBpm',
                              icon: Icons.show_chart_rounded,
                              color: const Color(0xFF43A047),
                              bg: const Color(0xFFE8F5E9),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // Chart section
                      const Text(
                        'Grafik Detak Jantung & SpO₂',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF374151),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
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
                            // Legend
                            Row(
                              children: [
                                const SizedBox(width: 4),
                                _buildLegendDot(const Color(0xFFE53935)),
                                const SizedBox(width: 4),
                                const Text(
                                  'BPM',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                _buildLegendDot(const Color(0xFF2196F3)),
                                const SizedBox(width: 4),
                                const Text(
                                  'SpO₂ (%)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 200,
                              child: LineChart(
                                LineChartData(
                                  minY: 40,
                                  maxY: 120,
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    horizontalInterval: 10,
                                    getDrawingHorizontalLine: (value) => FlLine(
                                      color: const Color(0xFFE5E7EB),
                                      strokeWidth: 1,
                                    ),
                                  ),
                                  borderData: FlBorderData(
                                    show: true,
                                    border: const Border(
                                      bottom: BorderSide(
                                        color: Color(0xFFE5E7EB),
                                        width: 1,
                                      ),
                                      left: BorderSide(
                                        color: Color(0xFFE5E7EB),
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                  titlesData: FlTitlesData(
                                    leftTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        interval: 20,
                                        reservedSize: 32,
                                        getTitlesWidget: (value, meta) => Text(
                                          value.toInt().toString(),
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF9CA3AF),
                                          ),
                                        ),
                                      ),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 28,
                                        interval: 1,
                                        getTitlesWidget: (value, meta) {
                                          final idx = value.toInt();
                                          if (idx < 0 || idx >= chartData.length) {
                                            return const SizedBox.shrink();
                                          }
                                          final hour = _formatTimestamp(
                                              chartData[idx]['timestamp']);
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Text(
                                              hour,
                                              style: const TextStyle(
                                                fontSize: 9,
                                                color: Color(0xFF9CA3AF),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    topTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    rightTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                  ),
                                  lineTouchData: LineTouchData(
                                    touchTooltipData: LineTouchTooltipData(
                                      getTooltipItems: (touchedSpots) {
                                        return touchedSpots.map((spot) {
                                          final label = spot.barIndex == 0
                                              ? 'BPM'
                                              : 'SpO₂';
                                          return LineTooltipItem(
                                            '${spot.y.toInt()} $label',
                                            TextStyle(
                                              color: spot.barIndex == 0
                                                  ? const Color(0xFFE53935)
                                                  : const Color(0xFF2196F3),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          );
                                        }).toList();
                                      },
                                    ),
                                  ),
                                  lineBarsData: [
                                    // BPM line (red)
                                    LineChartBarData(
                                      spots: List.generate(
                                        chartData.length,
                                        (i) => FlSpot(
                                          i.toDouble(),
                                          (chartData[i]['bpm'] as int).toDouble(),
                                        ),
                                      ),
                                      isCurved: true,
                                      curveSmoothness: 0.35,
                                      color: const Color(0xFFE53935),
                                      barWidth: 2.5,
                                      isStrokeCapRound: true,
                                      dotData: FlDotData(
                                        show: true,
                                        getDotPainter: (spot, percent, bar, index) =>
                                            FlDotCirclePainter(
                                              radius: 4,
                                              color: Colors.white,
                                              strokeWidth: 2,
                                              strokeColor: const Color(0xFFE53935),
                                            ),
                                      ),
                                      belowBarData: BarAreaData(
                                        show: true,
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            const Color(
                                              0xFFE53935,
                                            ).withValues(alpha: 0.15),
                                            const Color(
                                              0xFFE53935,
                                            ).withValues(alpha: 0.0),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // SpO2 line (blue)
                                    LineChartBarData(
                                      spots: List.generate(
                                        chartData.length,
                                        (i) => FlSpot(
                                          i.toDouble(),
                                          (chartData[i]['spo2'] as int).toDouble(),
                                        ),
                                      ),
                                      isCurved: true,
                                      curveSmoothness: 0.35,
                                      color: const Color(0xFF2196F3),
                                      barWidth: 2.5,
                                      isStrokeCapRound: true,
                                      dotData: FlDotData(
                                        show: true,
                                        getDotPainter: (spot, percent, bar, index) =>
                                            FlDotCirclePainter(
                                              radius: 4,
                                              color: Colors.white,
                                              strokeWidth: 2,
                                              strokeColor: const Color(0xFF2196F3),
                                            ),
                                      ),
                                      belowBarData: BarAreaData(
                                        show: true,
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            const Color(
                                              0xFF2196F3,
                                            ).withValues(alpha: 0.12),
                                            const Color(
                                              0xFF2196F3,
                                            ).withValues(alpha: 0.0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Detail list
                      const Text(
                        'Detail Riwayat',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF374151),
                        ),
                      ),
                      const SizedBox(height: 12),

                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: hourlyData.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final d = hourlyData[index];
                          final int avgBpm = d['avgBpm'] as int;
                          final int minBpmVal = d['minBpm'] as int;
                          final int maxBpmVal = d['maxBpm'] as int;
                          final int avgSpo2 = d['avgSpo2'] as int;
                          final int minSpo2Val = d['minSpo2'] as int;
                          final int maxSpo2Val = d['maxSpo2'] as int;
                          final String displayTime = _formatFullTimestamp(d['timestamp']);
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
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE3F2FD),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    displayTime,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF2196F3),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _buildStatItem(
                                        Icons.favorite_rounded,
                                        'Avg BPM: $avgBpm (Min: $minBpmVal, Max: $maxBpmVal)',
                                        const Color(0xFFE53935),
                                      ),
                                      const SizedBox(height: 6),
                                      _buildStatItem(
                                        Icons.air,
                                        'Avg SpO₂: $avgSpo2% (Min: $minSpo2Val, Max: $maxSpo2Val)',
                                        const Color(0xFF2196F3),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 80),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildSummaryCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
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
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(IconData icon, String label, Color color) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Color(0xFF374151),
          ),
        ),
      ],
    );
  }

  Widget _buildLegendDot(Color color) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
