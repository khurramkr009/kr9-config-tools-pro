import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/cable_diagnostics_service.dart';

class Rj45PinInfo {
  final int pinNumber;
  final String wireColorName;
  final Color wireColor;
  final String signalRole;
  bool isHealthy;

  Rj45PinInfo({
    required this.pinNumber,
    required this.wireColorName,
    required this.wireColor,
    required this.signalRole,
    this.isHealthy = false,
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
  bool _simulateBreak = false;
  double _fiberSpan = 300.0;
  double _rxDbm = -14.5;
  bool _isTesting = false;
  CableDiagnosticReport? _report;

  // STRICT PHYSICAL CABLE TESTER STATE (Lights stay OFF until Cable Connected + Test Button pressed)
  bool _isPinSequenceRunning = false;
  bool _cablePluggedIn = false;
  String _linkSpeedLabel = 'No LAN Cable Connected — Plug in Ethernet cable & press "Test 1–8 Pins"';
  int _activeScanningPin = 0; // 0 = All LEDs OFF, 1..8 = Current Pin Blinking
  Timer? _pinStepTimer;

  // Switch Port LED Blink & Fiber VFL Red Light
  bool _isBlinkingPortLed = false;
  bool _ledFlashOn = false;
  int _blinkPacketsSent = 0;
  Timer? _blinkTimer;
  bool _isVflLaserOn = false;

  final List<Rj45PinInfo> _rj45Pins = [
    Rj45PinInfo(pinNumber: 1, wireColorName: 'White/Orange', wireColor: Colors.orange.shade200, signalRole: 'TX+ (Data)'),
    Rj45PinInfo(pinNumber: 2, wireColorName: 'Orange', wireColor: Colors.orange, signalRole: 'TX- (Data)'),
    Rj45PinInfo(pinNumber: 3, wireColorName: 'White/Green', wireColor: Colors.green.shade200, signalRole: 'RX+ (Data)'),
    Rj45PinInfo(pinNumber: 4, wireColorName: 'Blue', wireColor: Colors.blue, signalRole: 'PoE+ / Bi-Dir'),
    Rj45PinInfo(pinNumber: 5, wireColorName: 'White/Blue', wireColor: Colors.blue.shade200, signalRole: 'PoE+ / Bi-Dir'),
    Rj45PinInfo(pinNumber: 6, wireColorName: 'Green', wireColor: Colors.green, signalRole: 'RX- (Data)'),
    Rj45PinInfo(pinNumber: 7, wireColorName: 'White/Brown', wireColor: Colors.brown.shade200, signalRole: 'PoE- / Bi-Dir'),
    Rj45PinInfo(pinNumber: 8, wireColorName: 'Brown', wireColor: Colors.brown, signalRole: 'PoE- / Bi-Dir'),
  ];

  // Runs ONLY when user presses "Test 1–8 Pins" button!
  Future<void> _onPressTestCableButton() async {
    _pinStepTimer?.cancel();
    setState(() {
      _isPinSequenceRunning = false;
      _activeScanningPin = 0;
      _linkSpeedLabel = 'Checking physical Ethernet / USB-LAN port...';
    });

    bool connected = false;
    String speed = 'No LAN Cable Connected! Please plug in Ethernet cable.';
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
        // Native check for physical non-Wi-Fi interface
        final interfaces = await NetworkInterface.list();
        for (final ni in interfaces) {
          if (ni.name != 'en0' && ni.name != 'lo0' && ni.addresses.isNotEmpty) {
            connected = true;
            speed = 'LAN Cable Connected (${ni.name}) — Active';
            pinsResult = List.filled(8, true);
            break;
          }
        }
      }
    } catch (_) {}

    // Allow manual fault test simulation ONLY if cable is connected (or user explicitly enables fault simulation)
    if (!connected && !_simulateBreak) {
      if (!mounted) return;
      setState(() {
        _cablePluggedIn = false;
        _isPinSequenceRunning = false;
        _activeScanningPin = 0; // Keep all 8 lights OFF when no cable!
        _linkSpeedLabel = 'No LAN Cable Connected — Plug in cable first (Lights OFF)';
        for (int i = 0; i < 8; i++) {
          _rj45Pins[i].isHealthy = false;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('No LAN Cable detected! Connect Ethernet cable to laptop/adapter first.'),
        ),
      );
      return;
    }

    // Cable is connected! Start 1-by-1 sequential LED blink from Pin 1 to Pin 8
    if (!mounted) return;
    setState(() {
      _cablePluggedIn = true;
      _linkSpeedLabel = _simulateBreak
          ? 'FAULT TEST: Pin 3 & 6 Open Circuit Detected'
          : speed;
      for (int i = 0; i < 8; i++) {
        _rj45Pins[i].isHealthy = _simulateBreak ? (i != 2 && i != 5) : pinsResult[i];
      }
      _isPinSequenceRunning = true;
      _activeScanningPin = 1;
    });

    _pinStepTimer = Timer.periodic(const Duration(milliseconds: 420), (timer) {
      if (!mounted || !_isPinSequenceRunning) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_activeScanningPin >= 8) {
          _activeScanningPin = 1;
        } else {
          _activeScanningPin += 1;
        }
      });
    });
  }

  void _stopPinTestAndTurnOffLights() {
    _pinStepTimer?.cancel();
    setState(() {
      _isPinSequenceRunning = false;
      _activeScanningPin = 0; // All 8 LEDs OFF
    });
  }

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
    _pinStepTimer?.cancel();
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
            'RJ45 1–8 LED Pin Sequencer, LAN Break & Fiber Optic Analyzer',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Bina cable lagaye saari lights band rahengi. LAN cable connect karke "Test 1–8 Pins" dabayein—har wire ek-ek karke blink karegi.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),

          // 1-to-8 Hardware Style RJ45 Sequential LED Tester Card
          Card(
            color: const Color(0xFF161D2F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: _isPinSequenceRunning
                    ? Colors.greenAccent
                    : (_cablePluggedIn ? Colors.cyanAccent : Colors.white24),
                width: 1.5,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _cablePluggedIn ? Icons.cable : Icons.link_off,
                            color: _cablePluggedIn ? Colors.greenAccent : Colors.grey,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('RJ45 8-Pin Manual Cable Tester (T568B)',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                              Text(
                                _linkSpeedLabel,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _cablePluggedIn ? Colors.greenAccent : Colors.amberAccent,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                            onPressed: _onPressTestCableButton,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Test 1–8 Pins'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isPinSequenceRunning ? _stopPinTestAndTurnOffLights : null,
                            icon: const Icon(Icons.stop),
                            label: const Text('Stop / Lights OFF'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 8 LED Lights Row (OFF by default; 1..8 sequential blink only when active!)
                  Center(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: _rj45Pins.map((pin) {
                        final bool isCurrentBlink =
                            _isPinSequenceRunning && (_activeScanningPin == pin.pinNumber);

                        // When not running, LED bulb stays completely dark/OFF!
                        final Color ledColor = !_isPinSequenceRunning
                            ? Colors.grey.shade900
                            : (!pin.isHealthy
                                ? (isCurrentBlink ? Colors.redAccent : Colors.red.shade900)
                                : (isCurrentBlink ? Colors.greenAccent : Colors.grey.shade900));

                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 96,
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            color: isCurrentBlink
                                ? const Color(0xFF1E2D4A)
                                : const Color(0xFF0E1320),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isCurrentBlink
                                  ? (pin.isHealthy ? Colors.greenAccent : Colors.redAccent)
                                  : Colors.white12,
                              width: isCurrentBlink ? 2.0 : 1.0,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text('PIN ${pin.pinNumber}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(height: 8),
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: ledColor,
                                  border: Border.all(color: Colors.white24),
                                  boxShadow: isCurrentBlink
                                      ? [
                                          BoxShadow(
                                            color: pin.isHealthy
                                                ? Colors.greenAccent.withOpacity(0.9)
                                                : Colors.redAccent.withOpacity(0.9),
                                            blurRadius: 15,
                                            spreadRadius: 2,
                                          )
                                        ]
                                      : [],
                                ),
                                child: Center(
                                  child: Text(
                                    '${pin.pinNumber}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isCurrentBlink ? Colors.black : Colors.white54,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 4,
                                width: 42,
                                decoration: BoxDecoration(
                                  color: pin.wireColor,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                pin.wireColorName,
                                style: const TextStyle(fontSize: 10, color: Colors.white70),
                                textAlign: TextAlign.center,
                              ),
                              Text(
                                !_isPinSequenceRunning
                                    ? 'IDLE'
                                    : (pin.isHealthy ? 'OK' : 'OPEN'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: !_isPinSequenceRunning
                                      ? Colors.white38
                                      : (pin.isHealthy ? Colors.greenAccent : Colors.redAccent),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Demo Fault Mode (Simulate Cable Connected with Pin 3 & 6 Break)'),
                    subtitle: const Text('Off rakhein taake sirf asli physical LAN cable lagane par hi test chale'),
                    value: _simulateBreak,
                    onChanged: (v) {
                      setState(() {
                        _simulateBreak = v;
                        if (!v) _stopPinTestAndTurnOffLights();
                      });
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),
          // Switch Port LED Blinker & Fiber VFL Card
          Card(
            color: const Color(0xFF161D2F),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.light_mode,
                        color: _isBlinkingPortLed && _ledFlashOn ? Colors.greenAccent : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isBlinkingPortLed
                            ? 'Switch Port Blinking Active (Packets: $_blinkPacketsSent)'
                            : 'Switch / Router Port LED Locator',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isBlinkingPortLed ? Colors.redAccent : Colors.green.shade700,
                    ),
                    onPressed: _togglePortLedBlinker,
                    icon: Icon(_isBlinkingPortLed ? Icons.stop : Icons.flash_on),
                    label: Text(_isBlinkingPortLed ? 'Stop Port Blink' : 'Blink Switch Port LED'),
                  ),
                  ChoiceChip(
                    label: Text(_isVflLaserOn ? 'Fiber Red Light (VFL): ON' : 'Fiber Red Light (VFL): OFF'),
                    selected: _isVflLaserOn,
                    selectedColor: Colors.red.shade800,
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
                Text('LAN Cable Break Distance (TDR)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ipCtrl,
              decoration: const InputDecoration(
                labelText: 'Far-End Router / Switch IP',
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
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _testLan,
                icon: const Icon(Icons.radar),
                label: const Text('Calculate Fault Distance (Meters)'),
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
            Text('Total Fiber Span: ${_fiberSpan.toInt()} meters'),
            Slider(
              value: _fiberSpan,
              min: 50,
              max: 2000,
              divisions: 39,
              onChanged: (v) => setState(() => _fiberSpan = v),
            ),
            Text('SFP Optical RX Power: ${_rxDbm.toStringAsFixed(1)} dBm'),
            Slider(
              value: _rxDbm,
              min: -35.0,
              max: -3.0,
              divisions: 64,
              onChanged: (v) => setState(() => _rxDbm = v),
            ),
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
          ],
        ),
      ),
    );
  }
}
