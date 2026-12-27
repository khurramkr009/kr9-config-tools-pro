import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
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
  Map<String, dynamic>? _lastScanCache;

  Future<Map<String, dynamic>> _fetchFromBridge() async {
    final resp = await http
        .get(Uri.parse('$bridgeBaseUrl/scan'))
        .timeout(const Duration(seconds: 25));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    _lastScanCache = decoded;
    return decoded;
  }

  Future<WifiConnectionSummary> getCurrentWifiDetails() async {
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
        wifiName: 'Bridge Offline — Run ./start_chrome.sh in Terminal',
        myIp: '127.0.0.1',
        gatewayIp: 'Disconnected',
        subnetMask: '255.255.255.0',
        interfaceName: 'web',
        isBridgeConnected: false,
      );
    }
  }

  Stream<DiscoveredDevice> startFullNetworkScan({
    required bool enableBrandUdp,
    required bool enableOnvifUdp,
    required bool enableTcpSubnet,
  }) async* {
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
  }
}
