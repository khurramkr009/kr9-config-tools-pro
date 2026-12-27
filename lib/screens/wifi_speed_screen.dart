import 'package:flutter/material.dart';
import '../services/wifi_speed_service.dart';

class WifiSpeedScreen extends StatefulWidget {
  const WifiSpeedScreen({super.key});

  @override
  State<WifiSpeedScreen> createState() => _WifiSpeedScreenState();
}

class _WifiSpeedScreenState extends State<WifiSpeedScreen> {
  final _service = WifiSpeedService();
  WifiRouterAnalysis? _wifiInfo;
  SpeedTestResult? _speedResult;
  bool _is5Ghz = true;
  double _manualDbm = -54;
  bool _isRunningSpeed = false;
  String _stage = 'Ready';
  double _liveGauge = 0.0;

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
      _liveGauge = 0;
    });
    final res = await _service.runUniversalSpeedTest(
      gatewayIp: _wifiInfo?.gatewayIp ?? '192.168.1.1',
      onProgress: (stage, val) {
        if (!mounted) return;
        setState(() {
          _stage = stage;
          _liveGauge = val;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _speedResult = res;
      _isRunningSpeed = false;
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
            'Wi-Fi Signal, Router Distance & Universal Speed Test',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Wi-Fi ki signal strength (dBm), router se meter mein faasla, aur Internet + Local LAN ki real speed check karein.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 20),
          if (_wifiInfo != null) _buildWifiCard(_wifiInfo!),
          const SizedBox(height: 20),
          _buildSpeedTestCard(),
        ],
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
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withOpacity(0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi_tethering, color: color, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Connected Wi-Fi: ${w.ssid} (${w.frequencyBand})',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _refreshWifi,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Scan Signal'),
                ),
              ],
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                _metricBox('Router Distance', '~${w.estimatedDistanceMeters} Meters', Colors.cyanAccent),
                _metricBox('Signal Strength', '${w.signalDbm} dBm', color),
                _metricBox('PHY Link Speed', '${w.linkSpeedMbps} Mbps', Colors.greenAccent),
                _metricBox('Gateway IP', w.gatewayIp, Colors.white),
                _metricBox('BSSID / MAC', w.bssid, Colors.white70),
              ],
            ),
            const SizedBox(height: 14),
            Text('Status: ${w.signalQuality}',
                style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text('Advice: ${w.placementAdvice}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('5 GHz Band'),
                  selected: _is5Ghz,
                  onSelected: (v) {
                    setState(() => _is5Ghz = true);
                    _refreshWifi();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('2.4 GHz Band'),
                  selected: !_is5Ghz,
                  onSelected: (v) {
                    setState(() => _is5Ghz = false);
                    _refreshWifi();
                  },
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Slider(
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
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _metricBox(String label, String val, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(height: 4),
          Text(val, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: c)),
        ],
      ),
    );
  }

  Widget _buildSpeedTestCard() {
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Universal Speed Test (Wi-Fi / LAN / Fiber / 5G)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00D2FF),
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _isRunningSpeed ? null : _startSpeedTest,
                  icon: const Icon(Icons.speed),
                  label: Text(_isRunningSpeed ? _stage : 'GO - Start Speed Test'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isRunningSpeed) ...[
              LinearProgressIndicator(value: (_liveGauge / 200).clamp(0.1, 1.0)),
              const SizedBox(height: 8),
              Text('Live Throughput: ${_liveGauge.toStringAsFixed(1)} Mbps ($_stage)'),
            ],
            if (_speedResult != null) ...[
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  _metricBox('Download Speed', '${_speedResult!.downloadMbps} Mbps', Colors.cyanAccent),
                  _metricBox('Upload Speed', '${_speedResult!.uploadMbps} Mbps', Colors.greenAccent),
                  _metricBox('Ping Latency', '${_speedResult!.pingMs} ms', Colors.amberAccent),
                  _metricBox('Jitter', '${_speedResult!.jitterMs} ms', Colors.white),
                  _metricBox('Local LAN / Router', '${_speedResult!.lanGatewayMbps} Mbps', Colors.purpleAccent),
                ],
              ),
              const SizedBox(height: 12),
              Text('CCTV & Network Verdict: ${_speedResult!.connectionGrade}',
                  style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
            ]
          ],
        ),
      ),
    );
  }
}
