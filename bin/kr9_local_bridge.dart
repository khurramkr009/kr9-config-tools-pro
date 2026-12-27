import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 49152);
  stdout.writeln('KR9 Local Scanner Bridge active on http://127.0.0.1:49152');

  await for (final req in server) {
    req.response.headers
      ..add('Access-Control-Allow-Origin', '*')
      ..add('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
      ..add('Access-Control-Allow-Headers', 'Content-Type')
      ..contentType = ContentType.json;

    if (req.method == 'OPTIONS') {
      await req.response.close();
      continue;
    }

    if (req.uri.path == '/scan') {
      final data = await _performRealMacScan();
      req.response.write(jsonEncode(data));
      await req.response.close();
    } else if (req.uri.path == '/blink') {
      final targetIp = req.uri.queryParameters['ip'] ?? '192.168.1.1';
      await _sendBlinkBurst(targetIp);
      req.response.write(jsonEncode({'status': 'blinked', 'ip': targetIp}));
      await req.response.close();
    } else {
      req.response.write(jsonEncode({'status': 'online', 'version': '4.0.0'}));
      await req.response.close();
    }
  }
}

Future<void> _sendBlinkBurst(String ip) async {
  try {
    final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    udp.broadcastEnabled = true;
    final packet = List<int>.filled(1024, 0xAA);
    for (int i = 0; i < 25; i++) {
      udp.send(packet, InternetAddress(ip), 9);
    }
    udp.close();
  } catch (_) {}
}

String _lookupVendor(String mac) {
  final p = mac.toUpperCase();
  if (p.startsWith('4C:11:BF') || p.startsWith('C0:56:E3') || p.startsWith('BC:AD:28')) return 'Hikvision / EZVIZ';
  if (p.startsWith('9C:B6:54') || p.startsWith('3C:EF:8C') || p.startsWith('E0:50:8B')) return 'Dahua Technology';
  if (p.startsWith('A4:14:37')) return 'EZVIZ Smart';
  if (p.startsWith('48:DB:50') || p.startsWith('00:E0:FC') || p.startsWith('28:6E:D4') || p.startsWith('E4:68:A3')) {
    return 'Huawei Fiber Modem';
  }
  if (p.startsWith('C0:25:E9') || p.startsWith('50:C7:BF') || p.startsWith('D8:0D:17')) return 'TP-Link Router';
  if (p.startsWith('F0:18:98') || p.startsWith('AC:BC:32') || p.startsWith('A4:83:E7') || p.startsWith('DC:A9:04')) {
    return 'Apple (Mac / iPhone)';
  }
  if (p.startsWith('38:01:95') || p.startsWith('CC:B1:1A')) return 'Samsung Device';
  if (p.startsWith('28:6C:07') || p.startsWith('64:CC:2E')) return 'Xiaomi / Redmi';
  return 'Wi-Fi / LAN Client';
}

Future<List<int>> _checkPorts(String ip) async {
  const ports = [80, 443, 554, 8000, 37777, 34567, 8080];
  final open = <int>[];
  await Future.wait(ports.map((port) async {
    try {
      final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 220));
      open.add(port);
      s.destroy();
    } catch (_) {}
  }));
  open.sort();
  return open;
}

Future<Map<String, dynamic>> _performRealMacScan() async {
  String wifiName = 'Connected Wi-Fi';
  String myIp = 'Unknown';
  String gateway = 'Unknown';
  String iface = 'en0';

  try {
    final routeRes = await Process.run('route', ['-n', 'get', 'default']);
    final routeOut = routeRes.stdout.toString();
    final gwMatch = RegExp(r'gateway:\s*(\d+\.\d+\.\d+\.\d+)').firstMatch(routeOut);
    final ifMatch = RegExp(r'interface:\s*([^\s]+)').firstMatch(routeOut);
    if (gwMatch != null) gateway = gwMatch.group(1)!;
    if (ifMatch != null) iface = ifMatch.group(1)!;

    final ipRes = await Process.run('ipconfig', ['getifaddr', iface]);
    if (ipRes.stdout.toString().trim().isNotEmpty) {
      myIp = ipRes.stdout.toString().trim();
    }

    final wifiRes = await Process.run('networksetup', ['-getairportnetwork', iface]);
    final wifiOut = wifiRes.stdout.toString();
    if (wifiOut.contains(':')) {
      wifiName = wifiOut.split(':').last.trim();
    } else {
      wifiName = 'Active Interface ($iface)';
    }
  } catch (_) {}

  final devices = <Map<String, dynamic>>[];
  final seen = <String>{};

  if (myIp.contains('.')) {
    seen.add(myIp);
    devices.add({
      'id': myIp,
      'ip': myIp,
      'mac': 'THIS-MACBOOK ($iface)',
      'hostName': 'This MacBook (Scanner Host)',
      'brand': 'Apple MacBook',
      'model': wifiName,
      'deviceType': 'Client',
      'discoveryProtocol': 'Local Wi-Fi Adapter',
      'openPorts': <int>[],
      'isActivated': true,
      'gateway': gateway,
    });

    final parts = myIp.split('.');
    final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';

    for (int s = 1; s <= 254; s += 64) {
      final batch = <Future<void>>[];
      for (int i = s; i < s + 64 && i <= 254; i++) {
        batch.add(Process.run('ping', ['-c', '1', '-t', '1', '$subnet.$i']).then((_) {}).catchError((_) {}));
      }
      await Future.wait(batch);
    }

    final arpRes = await Process.run('arp', ['-a']);
    final lines = arpRes.stdout.toString().split('\n');
    final regex = RegExp(r'^([^\s]+)\s+\((\d+\.\d+\.\d+\.\d+)\)\s+at\s+([0-9a-fA-F:]+)');

    for (final line in lines) {
      final m = regex.firstMatch(line.trim());
      if (m != null) {
        final rawHost = m.group(1)!;
        final ip = m.group(2)!;
        final rawMac = m.group(3)!;
        if (rawMac.contains('incomplete') || rawMac.toLowerCase().contains('ff:ff:ff') || ip.endsWith('.255')) continue;
        if (!ip.startsWith('$subnet.')) continue;

        final cleanMac = rawMac.split(':').map((e) => e.padLeft(2, '0').toUpperCase()).join(':');
        if (seen.add(ip)) {
          final ports = await _checkPorts(ip);
          final vendor = _lookupVendor(cleanMac);
          final isModem = ip == gateway;
          final isCam = ports.contains(554) || ports.contains(8000) || ports.contains(37777) ||
              vendor.contains('Hikvision') || vendor.contains('Dahua') || vendor.contains('EZVIZ');

          devices.add({
            'id': ip,
            'ip': ip,
            'mac': cleanMac,
            'hostName': isModem ? 'Main Modem / Gateway ($rawHost)' : (rawHost == '?' ? 'Device-$ip' : rawHost),
            'brand': isModem
                ? (vendor == 'Wi-Fi / LAN Client' ? 'Fiber Modem / Gateway' : vendor)
                : (ports.contains(8000) ? 'Hikvision / EZVIZ' : (ports.contains(37777) ? 'Dahua' : vendor)),
            'model': isModem ? 'Gateway ($gateway)' : (isCam ? 'IP Camera / NVR' : 'Wi-Fi Client'),
            'deviceType': isModem ? 'Router' : (isCam ? 'IPC' : 'Client'),
            'discoveryProtocol': 'Real Mac Wi-Fi ARP + TCP',
            'openPorts': ports,
            'isActivated': true,
            'gateway': gateway,
          });
        }
      }
    }
  }

  return {
    'wifiName': wifiName,
    'myIp': myIp,
    'gatewayIp': gateway,
    'interfaceName': iface,
    'devices': devices,
  };
}
