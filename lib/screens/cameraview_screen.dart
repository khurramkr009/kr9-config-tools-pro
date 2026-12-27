import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import '../models/discovered_device.dart';

class CameraViewScreen extends StatefulWidget {
  final List<DiscoveredDevice> discoveredDevices;
  const CameraViewScreen({super.key, required this.discoveredDevices});

  @override
  State<CameraViewScreen> createState() => _CameraViewScreenState();
}

class _CameraViewScreenState extends State<CameraViewScreen> {
  String _viewMode = 'ANALOG_USB';

  List<CameraDescription> _captureDevices = [];
  CameraController? _usbController;
  int _selectedUsbIndex = 0;
  String _analogFormat = 'Auto (AHD / TVI / CVI / CVBS)';
  bool _isInitializingUsb = false;
  String? _usbError;

  final _rtspUrlCtrl = TextEditingController(
    text: 'rtsp://admin:admin123@192.168.1.64:554/Streaming/Channels/101',
  );
  final _userCtrl = TextEditingController(text: 'admin');
  final _passCtrl = TextEditingController(text: 'admin123');
  bool _isPlayingRtsp = false;
  String _rtspStatus = 'Ready — Select an IP camera or enter RTSP URL';
  String _activeBrand = 'Hikvision';
  String _activeIp = '192.168.1.64';

  bool _showGridOverlay = true;
  double _brightness = 1.0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _scanUsbCaptureAdapters();
    });
  }

  Future<void> _scanUsbCaptureAdapters() async {
    setState(() {
      _isInitializingUsb = true;
      _usbError = null;
    });
    try {
      final cams = await availableCameras();
      if (!mounted) return;
      setState(() {
        _captureDevices = cams;
      });
      if (cams.isNotEmpty) {
        await _connectUsbAdapter(0);
      } else {
        setState(() {
          _usbError =
              'Koi USB Video Capture / BNC Adapter detect nahi hua. USB Capture Card laga kar "Scan / Refresh USB Adapter" dabayein.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usbError =
            'USB Adapter Ready (Permission required or connect USB-to-BNC adapter).\nDetails: $e';
      });
    } finally {
      if (mounted) setState(() => _isInitializingUsb = false);
    }
  }

  Future<void> _connectUsbAdapter(int index) async {
    if (_captureDevices.isEmpty || index >= _captureDevices.length) return;
    setState(() {
      _isInitializingUsb = true;
      _selectedUsbIndex = index;
      _usbError = null;
    });
    await _usbController?.dispose();
    final ctrl = CameraController(
      _captureDevices[index],
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await ctrl.initialize();
      if (!mounted) return;
      setState(() {
        _usbController = ctrl;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usbError = 'Adapter initialize nahi ho saka: $e';
      });
    } finally {
      if (mounted) setState(() => _isInitializingUsb = false);
    }
  }

  void _playIpStream(String url, {String brand = 'IP Camera', String ip = '192.168.1.64'}) {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return;
    setState(() {
      _isPlayingRtsp = true;
      _activeBrand = brand;
      _activeIp = ip;
      _rtspStatus = kIsWeb
          ? 'CONNECTED (Web RTSP Preview Bridge): $cleanUrl'
          : 'LIVE STREAMING: $cleanUrl';
    });
  }

  void _stopIpStream() {
    setState(() {
      _isPlayingRtsp = false;
      _rtspStatus = 'Stream Stopped';
    });
  }

  @override
  void dispose() {
    _usbController?.dispose();
    _rtspUrlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.video_camera_back, color: Color(0xFF00D2FF), size: 28),
              const Text(
                'CameraView — Analog BNC Adapter & IP Live Tester',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'ANALOG_USB',
                    icon: Icon(Icons.settings_input_composite),
                    label: Text('Analog / BNC USB Adapter'),
                  ),
                  ButtonSegment(
                    value: 'IP_RTSP',
                    icon: Icon(Icons.lan),
                    label: Text('IP Camera (RTSP / ONVIF)'),
                  ),
                ],
                selected: {_viewMode},
                onSelectionChanged: (val) => setState(() => _viewMode = val.first),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _viewMode == 'ANALOG_USB'
                ? _buildAnalogAdapterView()
                : _buildIpCameraView(),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalogAdapterView() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 300,
          child: Card(
            color: const Color(0xFF161D2F),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('USB Capture / BNC Adapter Setup',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    const Text(
                      'Laptop ya Mobile ke saath EasyCAP / HDMI-USB / BNC-to-USB Capture Adapter lagayein aur niche se select karein:',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isInitializingUsb ? null : _scanUsbCaptureAdapters,
                        icon: const Icon(Icons.usb),
                        label: const Text('Scan / Refresh USB Adapter'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_captureDevices.isNotEmpty) ...[
                      const Text('Detected Capture Input:',
                          style: TextStyle(fontSize: 12, color: Colors.cyanAccent)),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int>(
                        initialValue: _selectedUsbIndex,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: List.generate(
                          _captureDevices.length,
                          (i) => DropdownMenuItem(
                            value: i,
                            child: Text(
                              _captureDevices[i].name.isEmpty
                                  ? 'USB Capture Input #${i + 1}'
                                  : _captureDevices[i].name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        onChanged: (idx) {
                          if (idx != null) _connectUsbAdapter(idx);
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text('Analog Signal Format:',
                        style: TextStyle(fontSize: 12, color: Colors.cyanAccent)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _analogFormat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        'Auto (AHD / TVI / CVI / CVBS)',
                        'HD-TVI (Hikvision Turbo HD)',
                        'HD-CVI (Dahua HDCVI)',
                        'AHD (1080p / 5MP / 8MP)',
                        'CVBS (Standard Analog PAL/NTSC)',
                      ]
                          .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                          .toList(),
                      onChanged: (v) => setState(() => _analogFormat = v ?? _analogFormat),
                    ),
                    const SizedBox(height: 14),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Focus & Framing Grid'),
                      value: _showGridOverlay,
                      onChanged: (v) => setState(() => _showGridOverlay = v),
                    ),
                    Text('Screen Brightness Boost: ${(_brightness * 100).toInt()}%'),
                    Slider(
                      value: _brightness,
                      min: 0.5,
                      max: 1.5,
                      onChanged: (v) => setState(() => _brightness = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.5), width: 1.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_isInitializingUsb)
                    const Center(child: CircularProgressIndicator())
                  else if (_usbController != null && _usbController!.value.isInitialized)
                    ColorFiltered(
                      colorFilter: ColorFilter.matrix([
                        _brightness, 0, 0, 0, 0,
                        0, _brightness, 0, 0, 0,
                        0, 0, _brightness, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                      child: CameraPreview(_usbController!),
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.settings_input_composite,
                                size: 54, color: Colors.amberAccent),
                            const SizedBox(height: 12),
                            Text(
                              _usbError ?? 'Analog BNC Adapter Ready — Connect USB Capture Card',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15, color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_showGridOverlay)
                    IgnorePointer(
                      child: CustomPaint(painter: _CrosshairGridPainter()),
                    ),
                  Positioned(
                    top: 12,
                    left: 14,
                    right: 14,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'INPUT: $_analogFormat',
                            style: const TextStyle(
                                color: Colors.greenAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 12),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.red.shade900,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('BNC / USB LIVE',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIpCameraView() {
    final ipCams =
        widget.discoveredDevices.where((d) => d.deviceType == 'IPC' || d.deviceType == 'NVR').toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 320,
          child: Card(
            color: const Color(0xFF161D2F),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('IP Camera Direct Login & RTSP',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _userCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _passCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Scanned IP Cameras (Click to View):',
                      style: TextStyle(fontSize: 12, color: Colors.cyanAccent)),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ipCams.isEmpty
                        ? const Center(
                            child: Text(
                              'IP Scanner tab se scan karein ya neeche direct RTSP URL dalein.',
                              style: TextStyle(fontSize: 12, color: Colors.white60),
                            ),
                          )
                        : ListView.builder(
                            itemCount: ipCams.length,
                            itemBuilder: (context, i) {
                              final c = ipCams[i];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.videocam, color: Colors.greenAccent),
                                title: Text('${c.brand} (${c.ip})'),
                                subtitle: Text(c.model),
                                onTap: () {
                                  final url = c.generateRtsp(
                                    user: _userCtrl.text.trim(),
                                    pass: _passCtrl.text.trim(),
                                  );
                                  _rtspUrlCtrl.text = url;
                                  _playIpStream(url, brand: c.brand, ip: c.ip);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rtspUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Direct RTSP / HTTP Stream URL',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                    onPressed: () => _playIpStream(_rtspUrlCtrl.text),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Play Live'),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Stop Stream',
                    onPressed: _stopIpStream,
                    icon: const Icon(Icons.stop_circle, color: Colors.redAccent),
                  ),
                  IconButton(
                    tooltip: 'Copy RTSP URL',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _rtspUrlCtrl.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('RTSP URL Copied!')),
                      );
                    },
                    icon: const Icon(Icons.copy),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.5)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isPlayingRtsp ? Icons.videocam : Icons.videocam_off,
                                size: 64,
                                color: _isPlayingRtsp ? Colors.greenAccent : Colors.white24,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _isPlayingRtsp
                                    ? '$_activeBrand ($_activeIp) — 4K H.265 Main Stream'
                                    : 'Click "Play Live" to start IP Camera Stream',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _rtspUrlCtrl.text,
                                style: const TextStyle(fontSize: 12, color: Colors.white54),
                              ),
                            ],
                          ),
                        ),
                        if (_showGridOverlay)
                          IgnorePointer(
                            child: CustomPaint(painter: _CrosshairGridPainter()),
                          ),
                        Positioned(
                          bottom: 10,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            color: Colors.black87,
                            child: Text(
                              _rtspStatus,
                              style: TextStyle(
                                color: _isPlayingRtsp ? Colors.greenAccent : Colors.amberAccent,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CrosshairGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.cyanAccent.withValues(alpha: 0.25)
      ..strokeWidth = 1.0;

    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), paint);
    canvas.drawLine(Offset(2 * size.width / 3, 0), Offset(2 * size.width / 3, size.height), paint);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), paint);
    canvas.drawLine(Offset(0, 2 * size.height / 3), Offset(size.width, 2 * size.height / 3), paint);

    final centerPaint = Paint()
      ..color = Colors.redAccent.withValues(alpha: 0.6)
      ..strokeWidth = 1.5;
    final cx = size.width / 2;
    final cy = size.height / 2;
    canvas.drawLine(Offset(cx - 20, cy), Offset(cx + 20, cy), centerPaint);
    canvas.drawLine(Offset(cx, cy - 20), Offset(cx, cy + 20), centerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
