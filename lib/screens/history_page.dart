import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/database_service.dart';

class HistoryScreen extends StatelessWidget {
  final String? deviceId;
  const HistoryScreen({super.key, required this.deviceId});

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

        final List<Map<String, dynamic>> historyData = snapshot.data ?? [];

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

        final chartData = historyData.take(10).toList().reversed.toList();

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
                        itemCount: historyData.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final d = historyData[index];
                          final int bpm = d['bpm'] as int;
                          final int spo2 = d['spo2'] as int;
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
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF2196F3),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                                    children: [
                                      _buildStatItem(
                                        Icons.favorite_rounded,
                                        '$bpm BPM',
                                        const Color(0xFFE53935),
                                      ),
                                      _buildStatItem(
                                        Icons.air,
                                        '$spo2% SpO₂',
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
