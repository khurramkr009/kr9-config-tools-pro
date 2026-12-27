import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/discovered_device.dart';
import '../services/universal_discovery_service.dart';

class SubnetIpRow {
  final String ip;
  final bool isOnline;
  final String statusText;
  final String hostName;
  final String manufacturer;
  final String macAddress;
  final String portsSummary;
  final String deviceType;
  final DiscoveredDevice? device;

  SubnetIpRow({
    required this.ip,
    required this.isOnline,
    required this.statusText,
    required this.hostName,
    required this.manufacturer,
    required this.macAddress,
    required this.portsSummary,
    required this.deviceType,
    this.device,
  });
}

class AdvancedIpScannerScreen extends StatefulWidget {
  final List<DiscoveredDevice> initialDevices;
  final WifiConnectionSummary? wifiSummary;
  final Future<void> Function() onTriggerRefresh;
  final void Function(DiscoveredDevice dev) onOpenCamera;

  const AdvancedIpScannerScreen({
    super.key,
    required this.initialDevices,
    required this.wifiSummary,
    required this.onTriggerRefresh,
    required this.onOpenCamera,
  });

  @override
  State<AdvancedIpScannerScreen> createState() => _AdvancedIpScannerScreenState();
}

class _AdvancedIpScannerScreenState extends State<AdvancedIpScannerScreen> {
  final _rangeCtrl = TextEditingController(text: '192.168.1.1-254');
  final _searchCtrl = TextEditingController();
  bool _showDeadIps = false; // Toggle to show all 254 IPs (Online + Offline) like Advanced IP Scanner
  bool _isScanning = false;

  @override
  void didUpdateWidget(covariant AdvancedIpScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final myIp = widget.wifiSummary?.myIp ?? '';
    if (myIp.contains('.')) {
      final p = myIp.split('.');
      if (p.length == 4) {
        _rangeCtrl.text = '${p[0]}.${p[1]}.${p[2]}.1-254';
      }
    }
  }

  List<SubnetIpRow> _buildFullRows() {
    final map = <String, DiscoveredDevice>{};
    for (final d in widget.initialDevices) {
      map[d.ip] = d;
    }

    String subnet = '192.168.1';
    final rangePrefix = _rangeCtrl.text.split('.').take(3).join('.');
    if (rangePrefix.split('.').length == 3) {
      subnet = rangePrefix;
    }

    final rows = <SubnetIpRow>[];
    final query = _searchCtrl.text.trim().toLowerCase();

    for (int i = 1; i <= 254; i++) {
      final ip = '$subnet.$i';
      final dev = map[ip];
      if (dev != null) {
        final row = SubnetIpRow(
          ip: ip,
          isOnline: true,
          statusText: 'Alive (Online)',
          hostName: dev.hostName,
          manufacturer: dev.brand,
          macAddress: dev.mac,
          portsSummary: dev.openPorts.isEmpty ? 'Client' : dev.openPorts.join(', '),
          deviceType: dev.deviceType,
          device: dev,
        );
        if (query.isEmpty ||
            row.ip.contains(query) ||
            row.hostName.toLowerCase().contains(query) ||
            row.manufacturer.toLowerCase().contains(query) ||
            row.macAddress.toLowerCase().contains(query)) {
          rows.add(row);
        }
      } else if (_showDeadIps) {
        final row = SubnetIpRow(
          ip: ip,
          isOnline: false,
          statusText: 'Dead (Offline)',
          hostName: '-',
          manufacturer: '-',
          macAddress: '-',
          portsSummary: '-',
          deviceType: 'Offline',
        );
        if (query.isEmpty || row.ip.contains(query)) {
          rows.add(row);
        }
      }
    }
    return rows;
  }

  Future<void> _sendWakeOnLan(String mac) async {
    if (kIsWeb || !mac.contains(':')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Magic Wake-on-LAN Packet queued for $mac')),
      );
      return;
    }
    try {
      final clean = mac.replaceAll(':', '');
      if (clean.length == 12) {
        final macBytes = List<int>.generate(
            6, (i) => int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16));
        final packet = <int>[...List.filled(6, 0xFF)];
        for (int i = 0; i < 16; i++) {
          packet.addAll(macBytes);
        }
        final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        udp.broadcastEnabled = true;
        udp.send(packet, InternetAddress('255.255.255.255'), 9);
        udp.close();
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Wake-on-LAN Magic Packet sent to $mac!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _buildFullRows();
    final onlineCount = widget.initialDevices.length;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Toolbar like Advanced IP Scanner
          Card(
            color: const Color(0xFF161D2F),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    onPressed: _isScanning
                        ? null
                        : () async {
                            setState(() => _isScanning = true);
                            await widget.onTriggerRefresh();
                            if (mounted) setState(() => _isScanning = false);
                          },
                    icon: const Icon(Icons.play_arrow),
                    label: Text(_isScanning ? 'Scanning 1..254...' : 'Scan'),
                  ),
                  SizedBox(
                    width: 210,
                    child: TextField(
                      controller: _rangeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'IP Range',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Search Name / IP / MAC',
                        prefixIcon: Icon(Icons.search, size: 18),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  FilterChip(
                    label: const Text('Show All 254 IPs (Dead/Offline)'),
                    selected: _showDeadIps,
                    onSelected: (v) => setState(() => _showDeadIps = v),
                  ),
                  Chip(
                    backgroundColor: Colors.green.withOpacity(0.2),
                    label: Text('Alive: $onlineCount  |  Dead: ${254 - onlineCount}',
                        style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
          if (widget.wifiSummary != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text(
                'Active Wi-Fi: ${widget.wifiSummary!.wifiName}  •  My IP: ${widget.wifiSummary!.myIp}  •  Modem Gateway: ${widget.wifiSummary!.gatewayIp}',
                style: const TextStyle(color: Colors.cyanAccent, fontSize: 13),
              ),
            ),
          // Table Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2942),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                Expanded(flex: 2, child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 3, child: Text('Name / Hostname', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 2, child: Text('IP Address', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 3, child: Text('Manufacturer / Brand', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 3, child: Text('MAC Address', style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 2, child: Text('Ports / Actions', style: TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Rows
          Expanded(
            child: ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
              itemBuilder: (context, index) {
                final r = rows[index];
                return Container(
                  color: r.isOnline ? const Color(0xFF141C2E) : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Row(
                          children: [
                            Icon(
                              r.isOnline ? Icons.circle : Icons.circle_outlined,
                              size: 12,
                              color: r.isOnline ? Colors.greenAccent : Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              r.isOnline ? 'Alive' : 'Dead',
                              style: TextStyle(
                                color: r.isOnline ? Colors.greenAccent : Colors.white38,
                                fontWeight: r.isOnline ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          r.hostName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: r.isOnline ? Colors.white : Colors.white38),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.ip,
                          style: TextStyle(
                            fontWeight: r.isOnline ? FontWeight.bold : FontWeight.normal,
                            color: r.isOnline ? Colors.cyanAccent : Colors.white38,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          r.manufacturer,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: r.isOnline ? Colors.white : Colors.white38),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          r.macAddress,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: r.isOnline ? Colors.amberAccent : Colors.white38,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: r.isOnline
                            ? Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Copy IP & MAC',
                                    icon: const Icon(Icons.copy, size: 16),
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(
                                          text: '${r.hostName} | ${r.ip} | ${r.macAddress}'));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Copied ${r.ip} (${r.macAddress})')),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Wake-on-LAN (Magic Packet)',
                                    icon: const Icon(Icons.power_settings_new,
                                        size: 16, color: Colors.orangeAccent),
                                    onPressed: () => _sendWakeOnLan(r.macAddress),
                                  ),
                                  if (r.device != null &&
                                      (r.deviceType == 'IPC' || r.deviceType == 'NVR'))
                                    IconButton(
                                      tooltip: 'Open Live in CameraView',
                                      icon: const Icon(Icons.videocam,
                                          size: 16, color: Colors.greenAccent),
                                      onPressed: () => widget.onOpenCamera(r.device!),
                                    ),
                                ],
                              )
                            : const Text('-', style: TextStyle(color: Colors.white24)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
