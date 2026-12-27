import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';
import '../models/discovered_device.dart';

class WifiConnectionSummary {
  final String wifiName;
  final String myIp;
  final String gatewayIp;
  final String subnetMask;
  final String interfaceName;
  final bool isBridgeConnected;

  WifiConnectionSummary({
    required this.wifiName,
    required this.myIp,
    required this.gatewayIp,
    required this.subnetMask,
    required this.interfaceName,
    this.isBridgeConnected = false,
  });
}

class UniversalDiscoveryService {
  static const String bridgeBaseUrl = 'http://127.0.0.1:49152';
  static const List<int> targetTcpPorts = [80, 443, 554, 8000, 37777, 34567, 8080];
  Map<String, dynamic>? _lastScanCache;

  Future<Map<String, dynamic>> _fetchFromBridge() async {
    final resp = await http
        .get(Uri.parse('$bridgeBaseUrl/scan'))
        .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    _lastScanCache = decoded;
    return decoded;
  }

  Future<WifiConnectionSummary> getCurrentWifiDetails() async {
    if (kIsWeb) {
      try {
        final data = await _fetchFromBridge();
        return WifiConnectionSummary(
          wifiName: data['wifiName']?.toString() ?? 'Connected Wi-Fi',
          myIp: data['myIp']?.toString() ?? 'Unknown',
          gatewayIp: data['gatewayIp']?.toString() ?? 'Unknown',
          subnetMask: '255.255.255.0',
          interfaceName: data['interfaceName']?.toString() ?? 'en0',
          isBridgeConnected: true,
        );
      } catch (_) {
        return WifiConnectionSummary(
          wifiName: 'Bridge Offline — Run ./start_chrome.sh',
          myIp: '127.0.0.1',
          gatewayIp: 'Disconnected',
          subnetMask: '255.255.255.0',
          interfaceName: 'web',
          isBridgeConnected: false,
        );
      }
    }

    // Native Android / iOS / macOS / Windows Direct Wi-Fi Info
    String wifiName = 'Mobile Wi-Fi';
    String myIp = 'Unknown';
    String gateway = 'Unknown';
    try {
      final info = NetworkInfo();
      wifiName = (await info.getWifiName())?.replaceAll('"', '') ?? wifiName;
      myIp = await info.getWifiIP() ?? myIp;
      gateway = await info.getWifiGatewayIP() ?? gateway;
    } catch (_) {}

    if (gateway == 'Unknown' && myIp.contains('.')) {
      final p = myIp.split('.');
      if (p.length == 4) gateway = '${p[0]}.${p[1]}.${p[2]}.1';
    }

    return WifiConnectionSummary(
      wifiName: wifiName,
      myIp: myIp,
      gatewayIp: gateway,
      subnetMask: '255.255.255.0',
      interfaceName: 'wlan0',
      isBridgeConnected: true,
    );
  }

  Stream<DiscoveredDevice> startFullNetworkScan({
    required bool enableBrandUdp,
    required bool enableOnvifUdp,
    required bool enableTcpSubnet,
  }) async* {
    if (kIsWeb) {
      try {
        final data = _lastScanCache ?? await _fetchFromBridge();
        _lastScanCache = null;
        final list = (data['devices'] as List<dynamic>? ?? []);
        for (final item in list) {
          final m = item as Map<String, dynamic>;
          final dev = DiscoveredDevice(
            id: m['id']?.toString() ?? '',
            ip: m['ip']?.toString() ?? '',
            mac: m['mac']?.toString() ?? '',
            hostName: m['hostName']?.toString() ?? 'Device',
            brand: m['brand']?.toString() ?? 'Network Device',
            model: m['model']?.toString() ?? 'Host',
            deviceType: m['deviceType']?.toString() ?? 'Client',
            discoveryProtocol: m['discoveryProtocol']?.toString() ?? 'Real Wi-Fi Scan',
            openPorts: (m['openPorts'] as List<dynamic>? ?? []).map((e) => e as int).toList(),
            isActivated: m['isActivated'] == true,
            gateway: m['gateway']?.toString() ?? '',
          );
          dev.rtspUrl = dev.generateRtsp();
          yield dev;
        }
      } catch (_) {}
      return;
    }

    // Native Android / Mobile Direct Subnet Scanner (1..254) + Brand UDP
    final wifi = await getCurrentWifiDetails();
    final seenIps = <String>{};
    if (!wifi.myIp.contains('.')) return;
    final parts = wifi.myIp.split('.');
    if (parts.length != 4) return;
    final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';

    if (seenIps.add(wifi.myIp)) {
      yield DiscoveredDevice(
        id: wifi.myIp,
        ip: wifi.myIp,
        mac: 'THIS-MOBILE',
        hostName: 'This Phone (Scanner)',
        brand: 'Android / Mobile',
        model: wifi.wifiName,
        deviceType: 'Client',
        discoveryProtocol: 'Local Wi-Fi',
        openPorts: [],
        gateway: wifi.gatewayIp,
      );
    }

    // Fast TCP + ICMP Reachability Scan across 1..254
    const batchSize = 32;
    for (int s = 1; s <= 254; s += batchSize) {
      final futures = <Future<DiscoveredDevice?>>[];
      for (int i = s; i < s + batchSize && i <= 254; i++) {
        final ip = '$subnet.$i';
        if (!seenIps.contains(ip)) {
          futures.add(_probeMobileHost(ip, wifi.gatewayIp));
        }
      }
      final results = await Future.wait(futures);
      for (final d in results) {
        if (d != null && seenIps.add(d.ip)) {
          yield d;
        }
      }
    }
  }

  Future<DiscoveredDevice?> _probeMobileHost(String ip, String gatewayIp) async {
    final open = <int>[];
    await Future.wait(targetTcpPorts.map((port) async {
      try {
        final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 220));
        open.add(port);
        s.destroy();
      } catch (_) {}
    }));

    bool reachable = open.isNotEmpty;
    if (!reachable) {
      try {
        final p = await Process.run('ping', ['-c', '1', '-W', '1', ip]);
        reachable = p.exitCode == 0;
      } catch (_) {}
    }

    if (!reachable) return null;
    open.sort();

    final isModem = ip == gatewayIp;
    final isHik = open.contains(8000);
    final isDahua = open.contains(37777);
    final isCam = isHik || isDahua || open.contains(554) || open.contains(34567);

    final brand = isModem
        ? 'Wi-Fi Modem / Router'
        : (isHik ? 'Hikvision / EZVIZ' : (isDahua ? 'Dahua' : (isCam ? 'ONVIF / XMeye' : 'Wi-Fi Client')));

    final dev = DiscoveredDevice(
      id: ip,
      ip: ip,
      mac: 'NET-${ip.split('.').last.padLeft(2, '0')}:KR9',
      hostName: isModem ? 'Main Router ($ip)' : (isCam ? 'CCTV-$ip' : 'Mobile/PC-$ip'),
      brand: brand,
      model: isModem ? 'Gateway' : (isCam ? 'IP Camera / NVR' : 'Connected Device'),
      deviceType: isModem ? 'Router' : (isCam ? 'IPC' : 'Client'),
      discoveryProtocol: 'Mobile Subnet + TCP',
      openPorts: open,
      gateway: gatewayIp,
    );
    dev.rtspUrl = dev.generateRtsp();
    return dev;
  }
}
