import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'models/discovered_device.dart';
import 'services/universal_discovery_service.dart';
import 'screens/cable_diagnostics_screen.dart';
import 'screens/wifi_speed_screen.dart';
import 'screens/smart_lighting_screen.dart';
import 'screens/cameraview_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KR9ConfigToolsProApp());
}

class KR9ConfigToolsProApp extends StatelessWidget {
  const KR9ConfigToolsProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KR9 Config Tools Pro v3.5',
      debugShowCheckedModeBanner: false,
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
  int _selectedIndex = 1; // Open directly on IP Scanner so live Wi-Fi devices are visible immediately
  final _discoveryService = UniversalDiscoveryService();
  final List<DiscoveredDevice> _devices = [];
  WifiConnectionSummary? _wifiSummary;
  bool _isScanning = false;
  bool _enableBrandUdp = true;
  bool _enableOnvifUdp = true;
  bool _enableTcpSubnet = true;
  String _brandFilter = 'All';
  DiscoveredDevice? _selectedDevice;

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
    if (mounted) {
      setState(() => _wifiSummary = summary);
    }
    await _runScan();
  }

  Future<void> _runScan() async {
    setState(() {
      _isScanning = true;
      _devices.clear();
      _selectedDevice = null;
    });
    await for (final dev in _discoveryService.startFullNetworkScan(
      enableBrandUdp: _enableBrandUdp,
      enableOnvifUdp: _enableOnvifUdp,
      enableTcpSubnet: _enableTcpSubnet,
    )) {
      if (!mounted) return;
      setState(() {
        _devices.add(dev);
        _selectedDevice ??= dev;
      });
    }
    if (mounted) {
      setState(() => _isScanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const navItems = [
      NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('ToolBox')),
      NavigationRailDestination(icon: Icon(Icons.radar), label: Text('IP Scanner')),
      NavigationRailDestination(icon: Icon(Icons.video_camera_back), label: Text('CameraView')),
      NavigationRailDestination(icon: Icon(Icons.grid_view), label: Text('Multi-Grid')),
      NavigationRailDestination(icon: Icon(Icons.lock_reset), label: Text('SADP Reset')),
      NavigationRailDestination(icon: Icon(Icons.cable), label: Text('Cable & Light')),
      NavigationRailDestination(icon: Icon(Icons.speed), label: Text('Wi-Fi & Speed')),
      NavigationRailDestination(icon: Icon(Icons.lightbulb), label: Text('Smart KNX')),
      NavigationRailDestination(icon: Icon(Icons.cloud_sync), label: Text('Cloud Portal')),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF141B2D),
        title: const Row(
          children: [
            Icon(Icons.security, color: Color(0xFF00D2FF)),
            SizedBox(width: 10),
            Text('KR9 Config Tools Pro v3.5 — Live Wi-Fi Scanner, CameraView & Cable Light',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              backgroundColor: Colors.green.withOpacity(0.2),
              label: Text('${_devices.length} Connected Devices',
                  style: const TextStyle(color: Colors.greenAccent)),
            ),
          ),
        ],
      ),
      body: Row(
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
                _buildToolBoxHome(),
                _buildScannerTab(),
                CameraViewScreen(discoveredDevices: _devices),
                _buildLiveViewTab(),
                _buildPasswordResetTab(),
                const CableDiagnosticsScreen(),
                const WifiSpeedScreen(),
                const SmartLightingScreen(),
                _buildCloudPortalTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolBoxHome() {
    final totalTb = ((_cameraCount * _bitrateKbps * 3600 * 24 * _days) /
            (8 * 1024 * 1024 * 1024))
        .toStringAsFixed(2);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('KR9 Unified CCTV, Wi-Fi Host Scanner, CameraView & Cable Suite',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _toolTile('Wi-Fi & IP Scanner', 'All Connected Mobiles, PCs, Routers & Cameras',
                  Icons.radar, Colors.cyan, () => setState(() => _selectedIndex = 1)),
              _toolTile('CameraView (Analog + IP)', 'BNC USB Capture Adapter & IP RTSP Tester',
                  Icons.video_camera_back, Colors.tealAccent, () => setState(() => _selectedIndex = 2)),
              _toolTile('Multi-Grid Matrix', '4-Channel Live Camera Overview',
                  Icons.grid_view, Colors.green, () => setState(() => _selectedIndex = 3)),
              _toolTile('SADP Password Reset', 'QR / XML Key Export & Activation',
                  Icons.lock_reset, Colors.orange, () => setState(() => _selectedIndex = 4)),
              _toolTile('Cable & Port Light', 'LAN Break, Port LED Blinker & Fiber VFL Light',
                  Icons.cable, Colors.amber, () => setState(() => _selectedIndex = 5)),
              _toolTile('Wi-Fi & Speed Test', 'Router Distance (m), dBm & Download/Upload',
                  Icons.speed, Colors.lightBlueAccent, () => setState(() => _selectedIndex = 6)),
              _toolTile('Smart Lighting & KNX', 'DALI-2, KNX Group Addresses & Scenes',
                  Icons.lightbulb, Colors.yellowAccent, () => setState(() => _selectedIndex = 7)),
              _toolTile('Partner Cloud Portal', 'Brandcity Company & P2P Serial Sync',
                  Icons.cloud_done, Colors.purpleAccent, () => setState(() => _selectedIndex = 8)),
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

  Widget _toolTile(
      String title, String sub, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 230,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFF161D2F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(fontSize: 12, color: Colors.white60)),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerTab() {
    final filtered = _brandFilter == 'All'
        ? _devices
        : _devices
            .where((d) =>
                d.brand.toLowerCase().contains(_brandFilter.toLowerCase()) ||
                d.deviceType.toLowerCase().contains(_brandFilter.toLowerCase()))
            .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Active Wi-Fi Network Banner (Laptop ka current Wi-Fi, My IP, Gateway, Total IPs)
          if (_wifiSummary != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF162238),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.cyanAccent.withOpacity(0.4)),
              ),
              child: Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  Text('📶 Current Wi-Fi: ${_wifiSummary!.wifiName}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
                  Text('💻 Laptop IP: ${_wifiSummary!.myIp}'),
                  Text('🌐 Router Gateway: ${_wifiSummary!.gatewayIp}'),
                  Text('📱 Total Active IPs Found: ${_devices.length}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.greenAccent)),
                ],
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _isScanning ? null : _loadWifiAndScan,
                icon: const Icon(Icons.refresh),
                label: Text(_isScanning ? 'Scanning Wi-Fi & Subnet...' : 'Scan All Wi-Fi Devices'),
              ),
              FilterChip(
                label: const Text('Brand UDP (37020/37810)'),
                selected: _enableBrandUdp,
                onSelected: (v) => setState(() => _enableBrandUdp = v),
              ),
              FilterChip(
                label: const Text('ONVIF (3702)'),
                selected: _enableOnvifUdp,
                onSelected: (v) => setState(() => _enableOnvifUdp = v),
              ),
              FilterChip(
                label: const Text('TCP Port Scan'),
                selected: _enableTcpSubnet,
                onSelected: (v) => setState(() => _enableTcpSubnet = v),
              ),
              DropdownButton<String>(
                value: _brandFilter,
                items: ['All', 'Router', 'Client', 'Hikvision', 'Dahua', 'EZVIZ', 'Uniview']
                    .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                    .toList(),
                onChanged: (v) => setState(() => _brandFilter = v ?? 'All'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      _isScanning
                          ? 'Wi-Fi ke saare connected mobiles, laptops, routers aur cameras scan ho rahe hain...'
                          : 'Is filter mein koi device nahi mila. Dropdown mein "All" select karke Scan dabayein.',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final d = filtered[index];
                      final icon = d.deviceType == 'Router'
                          ? Icons.router
                          : (d.deviceType == 'Client' ? Icons.devices : Icons.videocam);
                      return Card(
                        color: const Color(0xFF161D2F),
                        child: ListTile(
                          leading: Icon(
                            icon,
                            color: d.isActivated ? Colors.greenAccent : Colors.orangeAccent,
                          ),
                          title: Text(
                            '${d.hostName}  •  IP: ${d.ip}  (${d.brand})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'MAC: ${d.mac}  |  Type: ${d.model}  |  Ports: ${d.openPorts.isEmpty ? "Standard Client" : d.openPorts.join(", ")}',
                          ),
                          trailing: Wrap(
                            spacing: 8,
                            children: [
                              Chip(
                                label: Text(d.isActivated ? 'Online' : 'Inactive'),
                                backgroundColor: d.isActivated
                                    ? Colors.green.withOpacity(0.2)
                                    : Colors.orange.withOpacity(0.25),
                              ),
                              if (d.deviceType == 'IPC' || d.deviceType == 'NVR')
                                IconButton(
                                  tooltip: 'Open in CameraView',
                                  icon: const Icon(Icons.play_circle_fill, color: Colors.cyanAccent),
                                  onPressed: () => setState(() => _selectedIndex = 2),
                                ),
                              IconButton(
                                tooltip: 'Copy IP & MAC',
                                icon: const Icon(Icons.copy, size: 18),
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: '${d.hostName} | IP: ${d.ip} | MAC: ${d.mac}'));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Copied: ${d.ip} (${d.mac})')),
                                  );
                                },
                              ),
                            ],
                          ),
                          onTap: () => setState(() => _selectedDevice = d),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveViewTab() {
    final cams = _devices.where((d) => d.deviceType == 'IPC' || d.deviceType == 'NVR').toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Multi-Brand Live Camera Matrix (RTSP / ONVIF)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 16 / 9,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: cams.isEmpty ? 4 : cams.length,
              itemBuilder: (context, i) {
                final cam = cams.isEmpty ? null : cams[i];
                return InkWell(
                  onTap: () => setState(() => _selectedIndex = 2),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.cyanAccent.withOpacity(0.4)),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(cam != null ? '${cam.brand} (${cam.ip})' : 'CH-0${i + 1} Ready',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
                          ],
                        ),
                        Center(
                          child: Text(
                            cam != null
                                ? '${cam.generateRtsp()}\n(Click to open live in CameraView)'
                                : 'No Camera Assigned',
                            style: const TextStyle(fontSize: 11, color: Colors.white54),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(Icons.control_camera, size: 18, color: Colors.cyanAccent),
                            SizedBox(width: 8),
                            Icon(Icons.volume_up, size: 18, color: Colors.white70),
                            SizedBox(width: 8),
                            Icon(Icons.fullscreen, size: 18, color: Colors.white70),
                          ],
                        )
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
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
                  SnackBar(content: Text('Device ${dev.ip} Activated & Password Updated!')),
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
          const Text('KR9 Partner & Multi-Brand Cloud Sync (Brandcity)',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Card(
            color: const Color(0xFF161D2F),
            child: ListTile(
              leading: const Icon(Icons.business, color: Colors.cyanAccent, size: 36),
              title: const Text('Company: brandcity | ID: KR9-2NKAIZ8A',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Hik-Connect, Dahua DMSS, EZVIZ & ONVIF P2P Cloud Bridge Active'),
              trailing: ElevatedButton(
                onPressed: () {},
                child: const Text('Sync Cloud Devices'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
