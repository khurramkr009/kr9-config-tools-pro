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
  static const List<String> bridgeUrls = [
    'http://localhost:49152',
    'http://127.0.0.1:49152',
  ];
  static const List<int> targetTcpPorts = [80, 443, 554, 8000, 37777, 34567, 8080];
  Map<String, dynamic>? _lastScanCache;

  Future<Map<String, dynamic>> _fetchFromBridge(String path) async {
    for (final base in bridgeUrls) {
      try {
        final resp = await http
            .get(Uri.parse('$base$path'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          return jsonDecode(resp.body) as Map<String, dynamic>;
        }
      } catch (_) {}
    }
    throw Exception('Bridge unreachable');
  }

  Future<WifiConnectionSummary> getCurrentWifiDetails() async {
    if (kIsWeb) {
      try {
        final data = await _fetchFromBridge('/status');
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
          wifiName: 'Bridge Offline — Allow Chrome Local Network Permission',
          myIp: '127.0.0.1',
          gatewayIp: 'Disconnected',
          subnetMask: '255.255.255.0',
          interfaceName: 'web',
          isBridgeConnected: false,
        );
      }
    }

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
        final data = await _fetchFromBridge('/scan');
        _lastScanCache = data;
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
        mac: 'THIS-DEVICE',
        hostName: 'This Device (Scanner)',
        brand: 'Local Host',
        model: wifi.wifiName,
        deviceType: 'Client',
        discoveryProtocol: 'Local Wi-Fi',
        openPorts: [],
        gateway: wifi.gatewayIp,
      );
    }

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
        if (d != null && seenIps.add(d.ip)) yield d;
      }
    }
  }

  Future<DiscoveredDevice?> _probeMobileHost(String ip, String gatewayIp) async {
    final open = <int>[];
    await Future.wait(targetTcpPorts.map((port) async {
      try {
        final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 200));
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
    final isCam = open.contains(8000) || open.contains(37777) || open.contains(554);
    final dev = DiscoveredDevice(
      id: ip,
      ip: ip,
      mac: 'NET-${ip.split('.').last.padLeft(2, '0')}:KR9',
      hostName: isModem ? 'Main Router ($ip)' : (isCam ? 'CCTV-$ip' : 'Client-$ip'),
      brand: isModem ? 'Wi-Fi Modem / Router' : (open.contains(8000) ? 'Hikvision' : (open.contains(37777) ? 'Dahua' : 'Wi-Fi Client')),
      model: isModem ? 'Gateway' : (isCam ? 'IP Camera / NVR' : 'Device'),
      deviceType: isModem ? 'Router' : (isCam ? 'IPC' : 'Client'),
      discoveryProtocol: 'Direct Subnet Scan',
      openPorts: open,
      gateway: gatewayIp,
    );
    dev.rtspUrl = dev.generateRtsp();
    return dev;
  }
}
