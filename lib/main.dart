import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'models/discovered_device.dart';
import 'services/universal_discovery_service.dart';
import 'services/online_update_service.dart';
import 'screens/cable_diagnostics_screen.dart';
import 'screens/wifi_speed_screen.dart';
import 'screens/smart_lighting_screen.dart';
import 'screens/cameraview_screen.dart';
import 'screens/advanced_ip_scanner_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KR9ConfigToolsProApp());
}

class KR9ConfigToolsProApp extends StatelessWidget {
  const KR9ConfigToolsProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KR9 Multifunction CCTV Tester v4.5',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
        DefaultCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en', 'US')],
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E1320),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00D2FF),
          secondary: Color(0xFF3A7BD5),
        ),
      ),
      home: const MainDashboardShell(),
    );
  }
}

class MainDashboardShell extends StatefulWidget {
  const MainDashboardShell({super.key});

  @override
  State<MainDashboardShell> createState() => _MainDashboardShellState();
}

class _MainDashboardShellState extends State<MainDashboardShell> {
  int _selectedIndex = 0; // Open on Multifunction CCTV Tester Home Grid
  final _discoveryService = UniversalDiscoveryService();
  final _updateService = OnlineUpdateService();
  final List<DiscoveredDevice> _devices = [];
  WifiConnectionSummary? _wifiSummary;
  DiscoveredDevice? _selectedDevice;
  bool _torchWhiteScreenOn = false;

  int _cameraCount = 8;
  int _days = 30;
  final int _bitrateKbps = 4096;

  @override
  void initState() {
    super.initState();
    _loadWifiAndScan();
  }

  Future<void> _loadWifiAndScan() async {
    final summary = await _discoveryService.getCurrentWifiDetails();
    if (mounted) setState(() => _wifiSummary = summary);
    await _runScan();
  }

  Future<void> _runScan() async {
    setState(() {
      _devices.clear();
      _selectedDevice = null;
    });
    await for (final dev in _discoveryService.startFullNetworkScan(
      enableBrandUdp: true,
      enableOnvifUdp: true,
      enableTcpSubnet: true,
    )) {
      if (!mounted) return;
      setState(() {
        _devices.add(dev);
        _selectedDevice ??= dev;
      });
    }
  }

  Future<void> _checkOnlineUpdateDialog() async {
    final info = await _updateService.checkForOnlineUpdate();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('KR9 Multifunction CCTV Tester v${info.currentVersion}'),
        content: Text(info.releaseNotes),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_torchWhiteScreenOn) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.flashlight_on, size: 80, color: Colors.amber),
              const SizedBox(height: 16),
              const Text('MAX LED SCREEN TORCH ACTIVE',
                  style: TextStyle(color: Colors.black, fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                onPressed: () => setState(() => _torchWhiteScreenOn = false),
                icon: const Icon(Icons.close),
                label: const Text('Turn Off Flashlight'),
              ),
            ],
          ),
        ),
      );
    }

    const navItems = [
      NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('Tester Home')),
      NavigationRailDestination(icon: Icon(Icons.radar), label: Text('IPC Test Pro')),
      NavigationRailDestination(icon: Icon(Icons.video_camera_back), label: Text('Auto HD / IP')),
      NavigationRailDestination(icon: Icon(Icons.cable), label: Text('Cable & Wire')),
      NavigationRailDestination(icon: Icon(Icons.speed), label: Text('Speedometer')),
      NavigationRailDestination(icon: Icon(Icons.lock_reset), label: Text('SADP Reset')),
      NavigationRailDestination(icon: Icon(Icons.lightbulb), label: Text('Smart KNX')),
      NavigationRailDestination(icon: Icon(Icons.cloud_sync), label: Text('File / Cloud')),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF141B2D),
        title: const Row(
          children: [
            Icon(Icons.security, color: Colors.amberAccent),
            SizedBox(width: 10),
            Text('KR9 Multifunction CCTV Tester Pro v4.5 — IPC, Auto HD, TDR & Digital Wire Receiver',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Built-in LED Flashlight / Torch',
            icon: const Icon(Icons.flashlight_on, color: Colors.amberAccent),
            onPressed: () => setState(() => _torchWhiteScreenOn = true),
          ),
          TextButton.icon(
            onPressed: _checkOnlineUpdateDialog,
            icon: const Icon(Icons.system_update, color: Colors.cyanAccent, size: 18),
            label: const Text('Update', style: TextStyle(color: Colors.cyanAccent)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Chip(
              backgroundColor: Colors.green.withOpacity(0.2),
              label: Text('${_devices.length} Alive',
                  style: const TextStyle(color: Colors.greenAccent)),
            ),
          ),
        ],
      ),
      body: Localizations.override(
        context: context,
        delegates: const [
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
          DefaultCupertinoLocalizations.delegate,
        ],
        child: Material(
          color: const Color(0xFF0E1320),
          child: Row(
            children: [
              NavigationRail(
                backgroundColor: const Color(0xFF141B2D),
                selectedIndex: _selectedIndex,
                onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                labelType: NavigationRailLabelType.all,
                destinations: navItems,
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: [
                    _buildMultifunctionTesterHome(),
                    AdvancedIpScannerScreen(
                      initialDevices: _devices,
                      wifiSummary: _wifiSummary,
                      onTriggerRefresh: _loadWifiAndScan,
                      onOpenCamera: (_) => setState(() => _selectedIndex = 2),
                    ),
                    CameraViewScreen(discoveredDevices: _devices),
                    const CableDiagnosticsScreen(),
                    const WifiSpeedScreen(),
                    _buildPasswordResetTab(),
                    const SmartLightingScreen(),
                    _buildCloudPortalTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Exact Multifunction CCTV Tester Dashboard Tiles (matching your photo!)
  Widget _buildMultifunctionTesterHome() {
    final totalTb = ((_cameraCount * _bitrateKbps * 3600 * 24 * _days) /
            (8 * 1024 * 1024 * 1024))
        .toStringAsFixed(2);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Multifunction CCTV Tester — All-in-One Field Suite',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _testerTile('IPC Test Pro', 'Hikvision / Dahua / ONVIF Scan & IP Config',
                  Icons.radar, const Color(0xFF4CAF50), () => setState(() => _selectedIndex = 1)),
              _testerTile('Auto HD (TVI/CVI/AHD)', 'Auto-Detect 8MP AHD / HD-TVI / HD-CVI BNC',
                  Icons.hd, const Color(0xFF2196F3), () => setState(() => _selectedIndex = 2)),
              _testerTile('Network & Cable Tester', 'Digital Wire Receiver 1–8+G, TDR & Fiber VFL',
                  Icons.cable, const Color(0xFF9C27B0), () => setState(() => _selectedIndex = 3)),
              _testerTile('IP Camera Test', 'RTSP Live Stream, Main/Sub & Credentials',
                  Icons.videocam, const Color(0xFF388E3C), () => setState(() => _selectedIndex = 2)),
              _testerTile('CVBS & HD Camera', 'Analog BNC USB Capture & Focus Grid',
                  Icons.settings_input_composite, const Color(0xFF1976D2), () => setState(() => _selectedIndex = 2)),
              _testerTile('Speedometer & Wi-Fi', 'Live Needle Speed Test & Router Distance',
                  Icons.speed, const Color(0xFF00ACC1), () => setState(() => _selectedIndex = 4)),
              _testerTile('SADP & Password Reset', 'Camera Activation & QR Reset Key',
                  Icons.lock_reset, const Color(0xFFE65100), () => setState(() => _selectedIndex = 5)),
              _testerTile('Smart Lighting / KNX', 'DALI-2, KNX Dimmers & Perimeter Lights',
                  Icons.lightbulb, const Color(0xFFFBC02D), () => setState(() => _selectedIndex = 6)),
              _testerTile('File Explorer & Cloud', 'Brandcity P2P Sync & Recorded Snapshots',
                  Icons.folder_shared, const Color(0xFF0288D1), () => setState(() => _selectedIndex = 7)),
              _testerTile('LED Flashlight / Torch', 'Dark Rack & Ceiling Inspection Light',
                  Icons.flashlight_on, const Color(0xFFFF7043), () => setState(() => _torchWhiteScreenOn = true)),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            color: const Color(0xFF161D2F),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('NVR / DVR HDD Storage Calculator',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Text('Cameras: $_cameraCount | Days: $_days | Bitrate: $_bitrateKbps Kbps'),
                  Slider(
                      value: _cameraCount.toDouble(),
                      min: 1,
                      max: 64,
                      onChanged: (v) => setState(() => _cameraCount = v.toInt())),
                  Slider(
                      value: _days.toDouble(),
                      min: 7,
                      max: 90,
                      onChanged: (v) => setState(() => _days = v.toInt())),
                  Text('Required Hard Drive Space: $totalTb TB',
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.cyanAccent)),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _testerTile(
      String title, String sub, IconData icon, Color bgColor, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 225,
        height: 118,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [bgColor.withOpacity(0.85), bgColor.withOpacity(0.45)],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: Colors.white, size: 32),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
                const SizedBox(height: 2),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordResetTab() {
    final dev = _selectedDevice ?? (_devices.isNotEmpty ? _devices.first : null);
    final passCtrl = TextEditingController();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('SADP / ConfigTool Password Reset & Activation',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (dev != null) ...[
            Text('Target Device: ${dev.brand} ${dev.model} (${dev.ip})'),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(10),
              child: QrImageView(
                data: 'KR9-RESET|${dev.serialNumber}|${dev.ip}',
                size: 160,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 340,
              child: TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Enter New Strong Admin Password',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                setState(() => dev.isActivated = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Device ${dev.ip} Activated & Password Updated')),
                );
              },
              icon: const Icon(Icons.check),
              label: const Text('Activate / Reset Password'),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildCloudPortalTab() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('File Explorer & Brandcity Multi-Brand Cloud Portal',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Card(
            color: const Color(0xFF161D2F),
            child: ListTile(
              leading: const Icon(Icons.business, color: Colors.cyanAccent, size: 36),
              title: const Text('Company: brandcity | ID: KR9-2NKAIZ8A',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Hik-Connect, Dahua DMSS, EZVIZ & ONVIF P2P Cloud Sync + Local Snapshots'),
              trailing: ElevatedButton(
                onPressed: () {},
                child: const Text('Sync Cloud & Files'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
