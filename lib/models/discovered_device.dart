class DiscoveredDevice {
  final String id;
  final String ip;
  final String mac;
  final String hostName;
  final String brand;
  final String model;
  final String deviceType; // Router, Mobile/PC, IPC, NVR, DVR, Printer
  final String discoveryProtocol;
  final List<int> openPorts;
  bool isActivated;
  String gateway;
  String subnetMask;
  String dns;
  String serialNumber;
  String rtspUrl;
  bool isOnline;

  DiscoveredDevice({
    required this.id,
    required this.ip,
    required this.mac,
    this.hostName = 'Unknown-Host',
    required this.brand,
    required this.model,
    required this.deviceType,
    required this.discoveryProtocol,
    required this.openPorts,
    this.isActivated = true,
    this.gateway = '192.168.1.1',
    this.subnetMask = '255.255.255.0',
    this.dns = '8.8.8.8',
    this.serialNumber = 'KR9-SN-8849201',
    this.rtspUrl = '',
    this.isOnline = true,
  });

  String generateRtsp({String user = 'admin', String pass = 'admin123'}) {
    final b = brand.toLowerCase();
    if (b.contains('hikvision') || b.contains('ezviz')) {
      return 'rtsp://$user:$pass@$ip:554/Streaming/Channels/101';
    } else if (b.contains('dahua') || b.contains('cp plus')) {
      return 'rtsp://$user:$pass@$ip:554/cam/realmonitor?channel=1&subtype=0';
    } else if (b.contains('uniview')) {
      return 'rtsp://$user:$pass@$ip:554/unicast/c1/s0/live';
    } else if (b.contains('xmeye')) {
      return 'rtsp://$user:$pass@$ip:554/user=$user&password=$pass&channel=1&stream=0.sdp';
    }
    return 'rtsp://$user:$pass@$ip:554/onvif1';
  }
}
