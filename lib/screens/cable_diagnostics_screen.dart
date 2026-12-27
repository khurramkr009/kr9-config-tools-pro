import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../services/cable_diagnostics_service.dart';

class CableDiagnosticsScreen extends StatefulWidget {
  const CableDiagnosticsScreen({super.key});

  @override
  State<CableDiagnosticsScreen> createState() => _CableDiagnosticsScreenState();
}

class _CableDiagnosticsScreenState extends State<CableDiagnosticsScreen> {
  final _service = CableDiagnosticsService();
  final _ipCtrl = TextEditingController(text: '192.168.1.1');
  double _cableLength = 50.0;
  bool _simulateBreak = false;
  double _fiberSpan = 300.0;
  double _rxDbm = -14.5;
  bool _isTesting = false;
  CableDiagnosticReport? _report;

  // Port LED Blink / Cable Tracer Light State
  bool _isBlinkingPortLed = false;
  bool _ledFlashOn = false;
  int _blinkPacketsSent = 0;
  Timer? _blinkTimer;

  // Fiber VFL Red Laser Light Pulse
  bool _isVflLaserOn = false;

  void _togglePortLedBlinker() {
    if (_isBlinkingPortLed) {
      _blinkTimer?.cancel();
      setState(() {
        _isBlinkingPortLed = false;
        _ledFlashOn = false;
      });
      return;
    }

    setState(() {
      _isBlinkingPortLed = true;
      _blinkPacketsSent = 0;
    });

    // Har 450ms baad burst traffic bhejta hai taake Switch/Router/NVR ki RJ45 Port Light blink kare
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 450), (timer) async {
      if (!mounted) return;
      setState(() {
        _ledFlashOn = !_ledFlashOn;
        if (_ledFlashOn) _blinkPacketsSent += 64;
      });

      if (!kIsWeb && _ledFlashOn) {
        try {
          final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
          udp.broadcastEnabled = true;
          final burst = List<int>.filled(1024, 0xAA);
          for (int i = 0; i < 12; i++) {
            udp.send(burst, InternetAddress(_ipCtrl.text.trim()), 9);
          }
          udp.close();
        } catch (_) {}
      }
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _ipCtrl.dispose();
    super.dispose();
  }

  Future<void> _testLan() async {
    setState(() => _isTesting = true);
    final res = await _service.runLanCableTest(
      targetIp: _ipCtrl.text.trim(),
      expectedLengthMeters: _cableLength,
      simulateFaultMode: _simulateBreak,
    );
    setState(() {
      _report = res;
      _isTesting = false;
    });
  }

  Future<void> _testFiber() async {
    setState(() => _isTesting = true);
    final res = await _service.runFiberOpticTest(
      totalFiberSpanMeters: _fiberSpan,
      currentRxPowerDbm: _rxDbm,
    );
    setState(() {
      _report = res;
      _isTesting = false;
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
            'LAN (Cat6), Fiber Optic & Port Light Blinker Analyzer',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Cable break distance check karein, aur Switch/Router ki RJ45 Port LED Light blink karke exact cable trace karein.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 18),
          // Port Light Blinker & VFL Laser Tracer Card
          Card(
            color: const Color(0xFF161D2F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: _isBlinkingPortLed ? Colors.greenAccent : Colors.white24,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 20,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isBlinkingPortLed
                              ? (_ledFlashOn ? Colors.greenAccent : Colors.green.shade900)
                              : Colors.grey.shade800,
                          boxShadow: _ledFlashOn
                              ? [const BoxShadow(color: Colors.greenAccent, blurRadius: 12)]
                              : [],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Switch / Router Port LED Light Blinker',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          Text(
                            _isBlinkingPortLed
                                ? 'BLINKING ACTIVE — Switch/Router ki port light check karein (Packets: $_blinkPacketsSent)'
                                : 'Switch mein lagi dher saari cables mein se apni cable pehchanne ke liye LED blink chalayein',
                            style: const TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ],
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isBlinkingPortLed ? Colors.redAccent : Colors.green.shade700,
                    ),
                    onPressed: _togglePortLedBlinker,
                    icon: Icon(_isBlinkingPortLed ? Icons.stop : Icons.light_mode),
                    label: Text(_isBlinkingPortLed ? 'Stop Port Light' : 'Blink Port Light'),
                  ),
                  FilterChip(
                    avatar: Icon(
                      Icons.flashlight_on,
                      color: _isVflLaserOn ? Colors.redAccent : Colors.white54,
                      size: 18,
                    ),
                    label: Text(_isVflLaserOn ? 'Fiber Red Light (VFL) ON' : 'Fiber Red Light (VFL)'),
                    selected: _isVflLaserOn,
                    onSelected: (v) => setState(() => _isVflLaserOn = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 850;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: isWide ? (constraints.maxWidth - 16) / 2 : constraints.maxWidth,
                    child: _buildLanCard(),
                  ),
                  SizedBox(
                    width: isWide ? (constraints.maxWidth - 16) / 2 : constraints.maxWidth,
                    child: _buildFiberCard(),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          if (_isTesting) const LinearProgressIndicator(),
          if (_report != null) _buildReportCard(_report!),
        ],
      ),
    );
  }

  Widget _buildLanCard() {
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.settings_ethernet, color: Colors.cyanAccent),
                SizedBox(width: 8),
                Text('LAN Copper Cable TDR & Pin Test',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ipCtrl,
              decoration: const InputDecoration(
                labelText: 'Far-End Device / Switch IP',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Text('Total Cable Run Length: ${_cableLength.toInt()} meters'),
            Slider(
              value: _cableLength,
              min: 5,
              max: 150,
              divisions: 29,
              onChanged: (v) => setState(() => _cableLength = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Simulate Break / Open Pair Test'),
              subtitle: const Text('Off rakhein real live socket/link test ke liye'),
              value: _simulateBreak,
              onChanged: (v) => setState(() => _simulateBreak = v),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _testLan,
                icon: const Icon(Icons.radar),
                label: const Text('Scan LAN Cable & Pin Pairs'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFiberCard() {
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.sensors, color: Colors.amberAccent),
                SizedBox(width: 8),
                Text('Fiber Optic SFP Power & Break Locator',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            Text('Total Fiber Spool / Span: ${_fiberSpan.toInt()} meters'),
            Slider(
              value: _fiberSpan,
              min: 50,
              max: 2000,
              divisions: 39,
              onChanged: (v) => setState(() => _fiberSpan = v),
            ),
            Text('SFP Optical RX Power: ${_rxDbm.toStringAsFixed(1)} dBm (Normal: -3 to -20 dBm)'),
            Slider(
              value: _rxDbm,
              min: -35.0,
              max: -3.0,
              divisions: 64,
              onChanged: (v) => setState(() => _rxDbm = v),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade700),
                onPressed: _testFiber,
                icon: const Icon(Icons.bolt),
                label: const Text('Analyze Fiber Link & Attenuation'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard(CableDiagnosticReport r) {
    final hasFault = r.faultDistanceMeters > 0;
    final statusColor = hasFault ? Colors.redAccent : Colors.greenAccent;
    return Card(
      color: const Color(0xFF1B2438),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: statusColor, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(hasFault ? Icons.warning_amber_rounded : Icons.check_circle,
                    color: statusColor, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${r.mediumType} — ${r.linkState}',
                    style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Text('Diagnosis: ${r.faultSummary}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Recommended Action: ${r.recommendedFix}',
                style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                Chip(label: Text('Total Span: ${r.totalDistanceMeters} m')),
                Chip(
                  backgroundColor: hasFault ? Colors.red.withValues(alpha: 0.25) : Colors.green.withValues(alpha: 0.2),
                  label: Text(hasFault
                      ? 'Estimated Fault Point: ${r.faultDistanceMeters} m'
                      : 'Fault Point: None (0 m)'),
                ),
                if (r.opticalRxPowerDbm != 0)
                  Chip(label: Text('Optical RX: ${r.opticalRxPowerDbm} dBm | Loss: ${r.fiberAttenuationDb} dB')),
                if (r.opticalRxPowerDbm == 0)
                  Chip(label: Text('Latency: ${r.latencyMs} ms | Loss: ${r.packetLossPercent}%')),
              ],
            ),
            if (r.pairs.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('RJ45 8-Pin Wiremap & TDR Distance:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...r.pairs.map((p) => ListTile(
                    dense: true,
                    leading: Icon(
                      p.status == 'OK' ? Icons.check_circle : Icons.error,
                      color: p.status == 'OK' ? Colors.greenAccent : Colors.redAccent,
                    ),
                    title: Text('${p.pairName} (${p.pins})'),
                    trailing: Text('${p.status} @ ${p.estimatedDistanceMeters} m',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: p.status == 'OK' ? Colors.greenAccent : Colors.redAccent)),
                  )),
            ]
          ],
        ),
      ),
    );
  }
}
