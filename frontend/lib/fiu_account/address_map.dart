import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

const _campus = LatLng(35.329921, 33.361406);
const _girne = LatLng(35.338, 33.319);
const _teal = Color(0xFF006D5F);

// Keep pins out of routing and preserve existing address strings unchanged.
class ProfileAddress {
  const ProfileAddress(this.label, this.point);
  final String label;
  final LatLng? point;

  static String coordinates(LatLng p) =>
      '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';

  String encode() {
    final pin = point;
    if (pin == null) {
      return label.trim();
    }
    return '${label.trim()} [pin: ${coordinates(pin)}]'.trim();
  }

  static ProfileAddress parse(String text) {
    final match = RegExp(
      r'(?:^| )\[pin: (-?\d{1,2}\.\d{6}), (-?\d{1,3}\.\d{6})\]$',
    ).firstMatch(text);
    if (match != null) {
      final lat = double.parse(match[1]!);
      final lon = double.parse(match[2]!);
      if (lat.abs() <= 85.051128 && lon.abs() <= 180) {
        return ProfileAddress(
          text.substring(0, match.start).trim(),
          LatLng(lat, lon),
        );
      }
    }
    return ProfileAddress(text, null);
  }
}

class AddressMapPage extends StatefulWidget {
  const AddressMapPage({super.key, this.initial, this.showTiles = true});
  final LatLng? initial;
  final bool showTiles;
  @override
  State<AddressMapPage> createState() => _AddressMapPageState();
}

class _AddressMapPageState extends State<AddressMapPage> {
  final _map = MapController();
  late LatLng? _pin = widget.initial;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _select(LatLng point) {
    if (point.latitude.abs() > 85.051128 || point.longitude.abs() > 180) {
      return;
    }
    setState(() => _pin = point);
  }

  void _zoom(double delta) {
    final camera = _map.camera;
    _map.move(camera.center, (camera.zoom + delta).clamp(4.0, 19.0).toDouble());
  }

  Future<void> _credit() async {
    try {
      if (await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
      )) {
        return;
      }
    } catch (_) {
      // The browser can decline external navigation.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Source link unavailable.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose address'),
        backgroundColor: const Color(0xff102e38),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            return Column(
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FlutterMap(
                        key: const ValueKey('address-map'),
                        mapController: _map,
                        options: MapOptions(
                          initialCenter: widget.initial ?? _campus,
                          initialZoom: widget.initial == null ? 16 : 18,
                          minZoom: 4,
                          maxZoom: 19,
                          onTap: (_, point) => _select(point),
                        ),
                        children: [
                          if (widget.showTiles)
                            TileLayer(
                              urlTemplate: const String.fromEnvironment(
                                'TILE_URL',
                                defaultValue:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              ),
                              userAgentPackageName:
                                  'com.ahmetsenel.fiu.accessiblenavigation',
                              maxNativeZoom: 19,
                            ),
                          if (pin != null)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: pin,
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.topCenter,
                                  child: const IgnorePointer(
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Icon(
                                          Icons.location_on,
                                          size: 48,
                                          color: Colors.white,
                                        ),
                                        Icon(
                                          Icons.location_on,
                                          size: 40,
                                          color: Color(0xffb1243c),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Material(
                          elevation: 2,
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () => _map.move(_campus, 17),
                                child: const Text('FIU'),
                              ),
                              TextButton(
                                onPressed: () => _map.move(_girne, 14),
                                child: const Text('Girne'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (box.maxHeight > 360)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Material(
                            color: Colors.white,
                            elevation: 2,
                            borderRadius: BorderRadius.circular(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Zoom in',
                                  onPressed: () => _zoom(1),
                                  icon: const Icon(Icons.add),
                                ),
                                IconButton(
                                  tooltip: 'Zoom out',
                                  onPressed: () => _zoom(-1),
                                  icon: const Icon(Icons.remove),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        left: 0,
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: Material(
                            color: Colors.white,
                            child: InkWell(
                              onTap: _credit,
                              child: const Padding(
                                padding: EdgeInsets.all(5),
                                child: Text(
                                  '© OpenStreetMap contributors',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            pin == null
                                ? 'Tap the map to drop a pin.'
                                : 'Selected pin · ${ProfileAddress.coordinates(pin)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _teal,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tap again to move the pin. Save your profile to keep it.',
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          key: const ValueKey('address-confirm'),
                          onPressed: pin == null
                              ? null
                              : () => Navigator.pop(context, pin),
                          icon: const Icon(Icons.check),
                          label: const Text('Use this location'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
