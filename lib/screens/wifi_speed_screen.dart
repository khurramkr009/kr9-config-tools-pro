import 'dart:math';
import 'package:flutter/material.dart';
import '../services/wifi_speed_service.dart';

class WifiSpeedScreen extends StatefulWidget {
  const WifiSpeedScreen({super.key});

  @override
  State<WifiSpeedScreen> createState() => _WifiSpeedScreenState();
}

class _WifiSpeedScreenState extends State<WifiSpeedScreen>
    with SingleTickerProviderStateMixin {
  final _service = WifiSpeedService();
  WifiRouterAnalysis? _wifiInfo;
  SpeedTestResult? _speedResult;
  bool _is5Ghz = true;
  double _manualDbm = -54;
  bool _isRunningSpeed = false;
  String _stage = 'Ready to Test';
  double _needleMbps = 0.0;

  @override
  void initState() {
    super.initState();
    _refreshWifi();
  }

  Future<void> _refreshWifi() async {
    final res = await _service.analyzeCurrentWifi(
      manualRssiDbm: _manualDbm.toInt(),
      is5Ghz: _is5Ghz,
    );
    if (mounted) setState(() => _wifiInfo = res);
  }

  Future<void> _startSpeedTest() async {
    setState(() {
      _isRunningSpeed = true;
      _needleMbps = 0.0;
      _stage = 'Initializing Speedometer...';
    });

    final res = await _service.runUniversalSpeedTest(
      gatewayIp: _wifiInfo?.gatewayIp ?? '192.168.1.1',
      onProgress: (stage, val) {
        if (!mounted) return;
        setState(() {
          _stage = stage;
          _needleMbps = val;
        });
      },
    );

    if (!mounted) return;
    setState(() {
      _speedResult = res;
      _needleMbps = res.downloadMbps;
      _isRunningSpeed = false;
      _stage = 'Test Completed';
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'KR9 Pro Speedometer & Wi-Fi Distance Analyzer',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 900;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: isWide ? (constraints.maxWidth - 16) * 0.52 : constraints.maxWidth,
                    child: _buildSpeedometerCard(),
                  ),
                  if (_wifiInfo != null)
                    SizedBox(
                      width: isWide ? (constraints.maxWidth - 16) * 0.48 : constraints.maxWidth,
                      child: _buildWifiCard(_wifiInfo!),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedometerCard() {
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.cyanAccent.withOpacity(0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Live Speedometer (Mbps)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Chip(
                  label: Text(_stage, style: const TextStyle(fontSize: 12)),
                  backgroundColor: Colors.cyan.withOpacity(0.15),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Animated Speedometer Gauge
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _needleMbps),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (context, animatedMbps, _) {
                return SizedBox(
                  width: 300,
                  height: 210,
                  child: CustomPaint(
                    painter: _SpeedometerPainter(speedMbps: animatedMbps, maxSpeed: 300),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: 220,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D2FF),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                onPressed: _isRunningSpeed ? null : _startSpeedTest,
                icon: const Icon(Icons.speed, size: 22),
                label: Text(
                  _isRunningSpeed ? 'TESTING...' : 'START SPEED TEST',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (_speedResult != null) ...[
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  _metricBox('Download', '${_speedResult!.downloadMbps} Mbps', Colors.cyanAccent),
                  _metricBox('Upload', '${_speedResult!.uploadMbps} Mbps', Colors.greenAccent),
                  _metricBox('Ping', '${_speedResult!.pingMs} ms', Colors.amberAccent),
                  _metricBox('Jitter', '${_speedResult!.jitterMs} ms', Colors.white),
                  _metricBox('LAN Speed', '${_speedResult!.lanGatewayMbps} Mbps', Colors.purpleAccent),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _speedResult!.connectionGrade,
                style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWifiCard(WifiRouterAnalysis w) {
    final color = w.signalDbm >= -60
        ? Colors.greenAccent
        : (w.signalDbm >= -72 ? Colors.amberAccent : Colors.redAccent);
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withOpacity(0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi_tethering, color: color, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Wi-Fi: ${w.ssid}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(onPressed: _refreshWifi, icon: const Icon(Icons.refresh)),
              ],
            ),
            const Divider(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                _metricBox('Router Distance', '~${w.estimatedDistanceMeters} m', Colors.cyanAccent),
                _metricBox('Signal Level', '${w.signalDbm} dBm', color),
                _metricBox('Link Rate', '${w.linkSpeedMbps} Mbps', Colors.greenAccent),
                _metricBox('Gateway IP', w.gatewayIp, Colors.white),
              ],
            ),
            const SizedBox(height: 14),
            Text('Quality: ${w.signalQuality}',
                style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(w.placementAdvice, style: const TextStyle(fontSize: 13, color: Colors.white70)),
            const SizedBox(height: 12),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('5 GHz'),
                  selected: _is5Ghz,
                  onSelected: (_) {
                    setState(() => _is5Ghz = true);
                    _refreshWifi();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('2.4 GHz'),
                  selected: !_is5Ghz,
                  onSelected: (_) {
                    setState(() => _is5Ghz = false);
                    _refreshWifi();
                  },
                ),
              ],
            ),
            Slider(
              value: _manualDbm,
              min: -90,
              max: -30,
              divisions: 60,
              label: '${_manualDbm.toInt()} dBm',
              onChanged: (v) {
                setState(() => _manualDbm = v);
                _refreshWifi();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricBox(String label, String val, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(height: 3),
          Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: c)),
        ],
      ),
    );
  }
}

class _SpeedometerPainter extends CustomPainter {
  final double speedMbps;
  final double maxSpeed;

  _SpeedometerPainter({required this.speedMbps, required this.maxSpeed});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.78);
    final radius = min(size.width * 0.44, size.height * 0.68);
    const startAngle = pi * 0.8;
    const sweepAngle = pi * 1.4;

    // Background track arc
    final bgPaint = Paint()
      ..color = Colors.white12
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepAngle, false, bgPaint);

    // Active speed progress arc
    final ratio = (speedMbps / maxSpeed).clamp(0.0, 1.0);
    final activePaint = Paint()
      ..shader = const SweepGradient(
        colors: [Colors.cyanAccent, Colors.greenAccent, Colors.amberAccent, Colors.redAccent],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweepAngle * ratio, false, activePaint);

    // Tick marks & numbers (0, 50, 100, 150, 200, 250, 300)
    const ticks = 6;
    for (int i = 0; i <= ticks; i++) {
      final tickRatio = i / ticks;
      final angle = startAngle + sweepAngle * tickRatio;
      final p1 = Offset(center.dx + (radius - 14) * cos(angle), center.dy + (radius - 14) * sin(angle));
      final p2 = Offset(center.dx + (radius - 24) * cos(angle), center.dy + (radius - 24) * sin(angle));
      canvas.drawLine(p1, p2, Paint()..color = Colors.white54..strokeWidth = 2);

      final labelVal = (maxSpeed * tickRatio).toInt().toString();
      final tp = TextPainter(
        text: TextSpan(text: labelVal, style: const TextStyle(color: Colors.white60, fontSize: 10)),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelOffset = Offset(
        center.dx + (radius - 38) * cos(angle) - tp.width / 2,
        center.dy + (radius - 38) * sin(angle) - tp.height / 2,
      );
      tp.paint(canvas, labelOffset);
    }

    // Speedometer Needle
    final needleAngle = startAngle + sweepAngle * ratio;
    final needleEnd = Offset(
      center.dx + (radius - 16) * cos(needleAngle),
      center.dy + (radius - 16) * sin(needleAngle),
    );
    canvas.drawLine(
      center,
      needleEnd,
      Paint()
        ..color = Colors.redAccent
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 9, Paint()..color = Colors.white);
    canvas.drawCircle(center, 5, Paint()..color = Colors.redAccent);

    // Digital Readout inside Gauge
    final speedText = TextPainter(
      text: TextSpan(
        text: '${speedMbps.toStringAsFixed(1)}\nMbps',
        style: const TextStyle(
          color: Colors.cyanAccent,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          height: 1.1,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    speedText.paint(
      canvas,
      Offset(center.dx - speedText.width / 2, center.dy + 14),
    );
  }

  @override
  bool shouldRepaint(covariant _SpeedometerPainter oldDelegate) =>
      oldDelegate.speedMbps != speedMbps;
}
