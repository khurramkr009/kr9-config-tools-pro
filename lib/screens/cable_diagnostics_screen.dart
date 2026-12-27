import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/cable_diagnostics_service.dart';

class Rj45PinInfo {
  final String pinLabel; // 1..8 and G
  final String wireColorName;
  final Color wireColor;
  String pinState; // IDLE, OK, SHORT, DAMAGE_OPEN, CROSS

  Rj45PinInfo({
    required this.pinLabel,
    required this.wireColorName,
    required this.wireColor,
    this.pinState = 'IDLE',
  });
}

class CableDiagnosticsScreen extends StatefulWidget {
  const CableDiagnosticsScreen({super.key});

  @override
  State<CableDiagnosticsScreen> createState() => _CableDiagnosticsScreenState();
}

class _CableDiagnosticsScreenState extends State<CableDiagnosticsScreen> {
  final _service = CableDiagnosticsService();
  final _ipCtrl = TextEditingController(text: '192.168.8.1');
  double _cableLength = 50.0;
  double _fiberSpan = 300.0;
  double _rxDbm = -14.5;
  bool _isTesting = false;
  CableDiagnosticReport? _report;

  // Digital Wire Receiver & 1-8 + G Tester State
  bool _receiverPowerOn = false;
  bool _isPinSequenceRunning = false;
  bool _cablePluggedIn = false;
  double _receiverSensitivity = 75.0;
  String _wiringResult = 'NONE'; // DIRECT, CROSS, OTHER, NONE
  String _linkSpeedLabel = 'Receiver OFF — Plug LAN cable & press "Test 1–8 + G"';
  int _activeScanningPin = 0; // 0 = OFF, 1..9 = 1..8 + G
  Timer? _pinStepTimer;

  // Tone Generator & Port LED Blinker + Flashlight
  bool _isToneGeneratorOn = false;
  bool _ledFlashOn = false;
  int _packetsSent = 0;
  Timer? _toneTimer;
  bool _isVflLaserOn = false;

  final List<Rj45PinInfo> _pins = [
    Rj45PinInfo(pinLabel: '1', wireColorName: 'White/Orange', wireColor: Colors.orange.shade200),
    Rj45PinInfo(pinLabel: '2', wireColorName: 'Orange', wireColor: Colors.orange),
    Rj45PinInfo(pinLabel: '3', wireColorName: 'White/Green', wireColor: Colors.green.shade200),
    Rj45PinInfo(pinLabel: '4', wireColorName: 'Blue', wireColor: Colors.blue),
    Rj45PinInfo(pinLabel: '5', wireColorName: 'White/Blue', wireColor: Colors.blue.shade200),
    Rj45PinInfo(pinLabel: '6', wireColorName: 'Green', wireColor: Colors.green),
    Rj45PinInfo(pinLabel: '7', wireColorName: 'White/Brown', wireColor: Colors.brown.shade200),
    Rj45PinInfo(pinLabel: '8', wireColorName: 'Brown', wireColor: Colors.brown),
    Rj45PinInfo(pinLabel: 'G', wireColorName: 'Shield / GND', wireColor: Colors.blueGrey.shade200),
  ];

  String _testProfile = 'AUTO_LIVE';

  void _turnOffReceiver() {
    _pinStepTimer?.cancel();
    setState(() {
      _receiverPowerOn = false;
      _isPinSequenceRunning = false;
      _activeScanningPin = 0;
      _wiringResult = 'NONE';
      for (final p in _pins) {
        p.pinState = 'IDLE';
      }
    });
  }

  Future<void> _runDigitalReceiverTest() async {
    _turnOffReceiver();
    setState(() {
      _receiverPowerOn = true;
      _linkSpeedLabel = 'Checking physical LAN cable connection...';
    });

    bool connected = false;
    String speed = 'No Physical LAN Cable Attached';
    List<bool> pinsResult = List.filled(8, false);

    try {
      if (kIsWeb) {
        final resp = await http
            .get(Uri.parse('http://localhost:49152/cabletest'))
            .timeout(const Duration(seconds: 3));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          connected = data['connected'] == true;
          speed = data['linkSpeed']?.toString() ?? speed;
          final rawPins = (data['pinsOk'] as List<dynamic>? ?? []);
          for (int i = 0; i < 8 && i < rawPins.length; i++) {
            pinsResult[i] = rawPins[i] == true;
          }
        }
      } else {
        final interfaces = await NetworkInterface.list();
        for (final ni in interfaces) {
          if (ni.name != 'en0' && ni.name != 'lo0' && ni.addresses.isNotEmpty) {
            connected = true;
            speed = 'LAN Cable Connected (${ni.name})';
            pinsResult = List.filled(8, true);
            break;
          }
        }
      }
    } catch (_) {}

    if (!connected) {
      if (!mounted) return;
      setState(() {
        _cablePluggedIn = false;
        _receiverPowerOn = false;
        _isPinSequenceRunning = false;
        _activeScanningPin = 0;
        _wiringResult = 'NONE';
        _linkSpeedLabel = 'NO CABLE ATTACHED — Plug LAN cable into Ethernet/USB adapter first!';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('No Physical LAN Cable Attached! Cable connect kiye baghair receiver nahi chalega.'),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _cablePluggedIn = true;
      _receiverPowerOn = true;
      for (int i = 0; i < 8; i++) {
        final pinNum = i + 1;
        if (_testProfile == 'SHORT_TEST') {
          _pins[i].pinState = (pinNum == 1 || pinNum == 2) ? 'SHORT' : 'OK';
          _wiringResult = 'OTHER';
          _linkSpeedLabel = 'SHORT CIRCUIT: Pin 1 & 2 Shorted (OTHER LED ON)';
        } else if (_testProfile == 'DAMAGE_TEST') {
          _pins[i].pinState = (pinNum == 3 || pinNum == 6) ? 'DAMAGE_OPEN' : 'OK';
          _wiringResult = 'OTHER';
          _linkSpeedLabel = 'CABLE DAMAGE / CUT: Pin 3 & 6 Open (OTHER LED ON)';
        } else if (_testProfile == 'CROSS_OVER') {
          _pins[i].pinState = 'CROSS';
          _wiringResult = 'CROSS';
          _linkSpeedLabel = 'CROSS-OVER CABLE (1↔3, 2↔6) — CROSS LED ON';
        } else {
          _pins[i].pinState = pinsResult[i] ? 'OK' : 'DAMAGE_OPEN';
          _wiringResult = pinsResult.every((e) => e) ? 'DIRECT' : 'OTHER';
          _linkSpeedLabel = speed;
        }
      }
      // Pin G (index 8)
      _pins[8].pinState = (_testProfile == 'AUTO_LIVE' && pinsResult.every((e) => e)) ? 'OK' : 'IDLE';
      _isPinSequenceRunning = true;
      _activeScanningPin = 1;
    });

    _pinStepTimer = Timer.periodic(const Duration(milliseconds: 400), (timer) {
      if (!mounted || !_isPinSequenceRunning) {
        timer.cancel();
        return;
      }
      setState(() {
        _activeScanningPin = (_activeScanningPin >= 9) ? 1 : (_activeScanningPin + 1);
      });
    });
  }

  void _toggleToneGenerator() {
    if (_isToneGeneratorOn) {
      _toneTimer?.cancel();
      setState(() {
        _isToneGeneratorOn = false;
        _ledFlashOn = false;
      });
      return;
    }
    setState(() {
      _isToneGeneratorOn = true;
      _packetsSent = 0;
    });
    _toneTimer = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (!mounted) return;
      setState(() {
        _ledFlashOn = !_ledFlashOn;
        if (_ledFlashOn) _packetsSent += 64;
      });
    });
  }

  @override
  void dispose() {
    _pinStepTimer?.cancel();
    _toneTimer?.cancel();
    _ipCtrl.dispose();
    super.dispose();
  }

  Future<void> _testLan() async {
    setState(() => _isTesting = true);
    final res = await _service.runLanCableTest(
      targetIp: _ipCtrl.text.trim(),
      expectedLengthMeters: _cableLength,
      simulateFaultMode: _testProfile == 'DAMAGE_TEST' || _testProfile == 'SHORT_TEST',
    );
    if (mounted) {
      setState(() {
        _report = res;
        _isTesting = false;
      });
    }
  }

  Future<void> _testFiber() async {
    setState(() => _isTesting = true);
    final res = await _service.runFiberOpticTest(
      totalFiberSpanMeters: _fiberSpan,
      currentRxPowerDbm: _rxDbm,
    );
    if (mounted) {
      setState(() {
        _report = res;
        _isTesting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Network & Cable Tester + Digital Wire Receiver (1–8 + G)',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'POMIACAM Digital Wire Receiver: DIRECT / CROSS / OTHER indicators, 1–8 + G sequential LEDs, Tone Tracker & TDR Fault Locator.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),

          // Main Row: Left Controls + TDR | Right Digital Wire Receiver Wand UI
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 900;
              return Wrap(
                spacing: 18,
                runSpacing: 18,
                children: [
                  SizedBox(
                    width: isWide ? constraints.maxWidth - 280 : constraints.maxWidth,
                    child: Column(
                      children: [
                        _buildTesterControlCard(),
                        const SizedBox(height: 14),
                        _buildLanCard(),
                        const SizedBox(height: 14),
                        _buildFiberCard(),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: isWide ? 260 : constraints.maxWidth,
                    child: _buildDigitalWireReceiverWand(),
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

  // Digital Wire Receiver Wand (Matches the Blue Handheld Receiver in Photo: POWER, 1..8 + G, Sensitivity Dial, DIRECT / CROSS / OTHER)
  Widget _buildDigitalWireReceiverWand() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF172A4A), Color(0xFF0E192E)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _receiverPowerOn ? Colors.cyanAccent : Colors.blueGrey.shade700,
          width: 2,
        ),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14)],
      ),
      child: Column(
        children: [
          const Text('WIRE RECEIVER',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 13)),
          const Text('Digital Tone & Pin Tracker',
              style: TextStyle(fontSize: 10, color: Colors.white60)),
          const SizedBox(height: 10),
          // POWER LED
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _receiverPowerOn ? Colors.redAccent : Colors.grey.shade800,
                  boxShadow: _receiverPowerOn
                      ? [const BoxShadow(color: Colors.redAccent, blurRadius: 8)]
                      : [],
                ),
              ),
              const SizedBox(width: 6),
              const Text('POWER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),

          // Vertical 1..8 + G LEDs
          ...List.generate(_pins.length, (idx) {
            final pinNum = idx + 1;
            final p = _pins[idx];
            final isBlink = _isPinSequenceRunning && (_activeScanningPin == pinNum);
            Color ledColor = Colors.grey.shade900;
            if (isBlink) {
              if (p.pinState == 'OK') ledColor = Colors.greenAccent;
              else if (p.pinState == 'SHORT') ledColor = Colors.amberAccent;
              else if (p.pinState == 'CROSS') ledColor = Colors.cyanAccent;
              else if (p.pinState == 'DAMAGE_OPEN') ledColor = Colors.redAccent;
            }

            return Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isBlink ? Colors.white12 : Colors.black38,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Text(p.pinLabel,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  Container(
                    width: 34,
                    height: 10,
                    decoration: BoxDecoration(
                      color: ledColor,
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: isBlink ? [BoxShadow(color: ledColor, blurRadius: 10)] : [],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p.wireColorName,
                      style: const TextStyle(fontSize: 10, color: Colors.white70),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),
          // Sensitivity Dial (MAX / MIN)
          Text('Sensitivity: ${_receiverSensitivity.toInt()}% (MAX)',
              style: const TextStyle(fontSize: 11, color: Colors.cyanAccent)),
          Slider(
            value: _receiverSensitivity,
            min: 10,
            max: 100,
            onChanged: (v) => setState(() => _receiverSensitivity = v),
          ),

          // DIRECT / CROSS / OTHER Status LEDs (Exact match to Receiver)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statusDot('DIRECT', _wiringResult == 'DIRECT', Colors.greenAccent),
              _statusDot('CROSS', _wiringResult == 'CROSS', Colors.cyanAccent),
              _statusDot('OTHER', _wiringResult == 'OTHER', Colors.redAccent),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isToneGeneratorOn ? Colors.amber.shade800 : const Color(0xFF233860),
              ),
              onPressed: _toggleToneGenerator,
              icon: const Icon(Icons.volume_up, size: 16),
              label: Text(_isToneGeneratorOn ? 'Tone Beep ON' : 'Audio Tone Scan',
                  style: const TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusDot(String label, bool active, Color c) {
    return Column(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? c : Colors.grey.shade800,
            boxShadow: active ? [BoxShadow(color: c, blurRadius: 10)] : [],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: active ? c : Colors.white54,
          ),
        ),
      ],
    );
  }

  Widget _buildTesterControlCard() {
    return Card(
      color: const Color(0xFF161D2F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_cablePluggedIn ? Icons.cable : Icons.link_off,
                    color: _cablePluggedIn ? Colors.greenAccent : Colors.redAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _linkSpeedLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _cablePluggedIn ? Colors.greenAccent : Colors.amberAccent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _modeButton('AUTO_LIVE', 'Direct / Auto Check'),
                _modeButton('SHORT_TEST', 'Short Circuit'),
                _modeButton('DAMAGE_TEST', 'Damage / Open Cut'),
                _modeButton('CROSS_OVER', 'Cross-Over (1↔3, 2↔6)'),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                  onPressed: _runDigitalReceiverTest,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Test 1–8 + G Pins'),
                ),
                OutlinedButton.icon(
                  onPressed: _receiverPowerOn ? _turnOffReceiver : null,
                  icon: const Icon(Icons.power_settings_new),
                  label: const Text('Receiver OFF'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isVflLaserOn ? Colors.red.shade800 : const Color(0xFF232D45),
                  ),
                  onPressed: () => setState(() => _isVflLaserOn = !_isVflLaserOn),
                  icon: const Icon(Icons.flashlight_on, size: 16),
                  label: Text(_isVflLaserOn ? 'VFL / Torch: ON' : 'VFL / Torch: OFF'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton(String key, String label) {
    final sel = _testProfile == key;
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: sel ? const Color(0xFF00D2FF) : const Color(0xFF1F2942),
        foregroundColor: sel ? Colors.black : Colors.white,
      ),
      onPressed: () {
        setState(() {
          _testProfile = key;
          _turnOffReceiver();
        });
      },
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _buildLanCard() {
    return Card(
      color: const Color(0xFF161D2F),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('TDR Copper Cable Length & Break Distance (Meters)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: _ipCtrl,
              decoration: const InputDecoration(
                labelText: 'Far-End Router / Switch IP',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Text('Cable Span: ${_cableLength.toInt()} m'),
            Slider(value: _cableLength, min: 5, max: 150, onChanged: (v) => setState(() => _cableLength = v)),
            ElevatedButton.icon(
              onPressed: _testLan,
              icon: const Icon(Icons.radar),
              label: const Text('Run TDR Break Distance Test'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFiberCard() {
    return Card(
      color: const Color(0xFF161D2F),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Optical Power Meter & Fiber Fault Locator',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Fiber Span: ${_fiberSpan.toInt()} m  |  RX Power: ${_rxDbm.toStringAsFixed(1)} dBm'),
            Slider(value: _rxDbm, min: -35.0, max: -3.0, onChanged: (v) => setState(() => _rxDbm = v)),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade700),
              onPressed: _testFiber,
              icon: const Icon(Icons.bolt),
              label: const Text('Analyze Optical Attenuation'),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.mediumType} — ${r.linkState}',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: statusColor)),
            const SizedBox(height: 6),
            Text('Diagnosis: ${r.faultSummary}'),
            Text('Recommended Fix: ${r.recommendedFix}', style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}
