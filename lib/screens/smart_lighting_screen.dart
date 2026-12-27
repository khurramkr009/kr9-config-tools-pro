import 'package:material_ui/material_ui.dart';

class LightingZone {
  final String id;
  final String name;
  final String protocol;
  final String groupAddress;
  bool isOn;
  double brightness;
  int kelvin;

  LightingZone({
    required this.id,
    required this.name,
    required this.protocol,
    required this.groupAddress,
    this.isOn = true,
    this.brightness = 80,
    this.kelvin = 4000,
  });
}

class SmartLightingScreen extends StatefulWidget {
  const SmartLightingScreen({super.key});

  @override
  State<SmartLightingScreen> createState() => _SmartLightingScreenState();
}

class _SmartLightingScreenState extends State<SmartLightingScreen> {
  final List<LightingZone> _zones = [
    LightingZone(id: '1', name: 'Main Lobby Chandelier', protocol: 'KNX IP Router', groupAddress: '1/1/1', brightness: 90, kelvin: 3200),
    LightingZone(id: '2', name: 'Outdoor Perimeter Floodlights', protocol: 'DALI-2 Gateway', groupAddress: '1/1/4', brightness: 100, kelvin: 5500),
    LightingZone(id: '3', name: 'Control Room Desk Strip', protocol: 'DMX512 / Art-Net', groupAddress: 'Universe 1 - Ch 12', brightness: 65, kelvin: 4000),
    LightingZone(id: '4', name: 'Parking & Gate Sensor Lights', protocol: 'KNX / Relay', groupAddress: '1/2/8', isOn: false, brightness: 50, kelvin: 5000),
  ];

  void _applyScene(String scene) {
    setState(() {
      for (final z in _zones) {
        if (scene == 'All ON') {
          z.isOn = true;
          z.brightness = 100;
        } else if (scene == 'All OFF') {
          z.isOn = false;
        } else if (scene == 'Night Security') {
          z.isOn = z.name.contains('Outdoor') || z.name.contains('Parking');
          z.brightness = 85;
        } else if (scene == 'Cinema / Dim') {
          z.isOn = true;
          z.brightness = 25;
          z.kelvin = 2700;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Smart Lighting, KNX / DALI-2 & Automation Controller',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Building lights, KNX group addresses, DALI dimmers, aur outdoor floodlights ko ek jagah se control karein.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            children: ['All ON', 'All OFF', 'Night Security', 'Cinema / Dim']
                .map((s) => ElevatedButton(
                      onPressed: () => _applyScene(s),
                      child: Text(s),
                    ))
                .toList(),
          ),
          const SizedBox(height: 18),
          ..._zones.map((z) => Card(
                color: const Color(0xFF161D2F),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            z.isOn ? Icons.lightbulb : Icons.lightbulb_outline,
                            color: z.isOn ? Colors.amberAccent : Colors.white38,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(z.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Text('${z.protocol} • Address: ${z.groupAddress}',
                                    style: const TextStyle(fontSize: 12, color: Colors.cyanAccent)),
                              ],
                            ),
                          ),
                          Switch(
                            value: z.isOn,
                            onChanged: (v) => setState(() => z.isOn = v),
                          ),
                        ],
                      ),
                      if (z.isOn) ...[
                        const SizedBox(height: 8),
                        Text('Brightness: ${z.brightness.toInt()}%  |  Color Temp: ${z.kelvin}K'),
                        Slider(
                          value: z.brightness,
                          min: 5,
                          max: 100,
                          onChanged: (v) => setState(() => z.brightness = v),
                        ),
                      ]
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }
}
