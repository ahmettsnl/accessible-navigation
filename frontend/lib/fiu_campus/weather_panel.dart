import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'campus_weather.dart';

const _navy = Color(0xff103440);
const _teal = Color(0xff006b61);

Future<void> showCampusWeather(BuildContext context, String profile) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (_) => WeatherPanel(profile: profile),
  );
}

class WeatherButton extends StatelessWidget {
  const WeatherButton({super.key, required this.profile});
  final String profile;

  @override
  Widget build(BuildContext context) {
    void open() => showCampusWeather(context, profile);
    const icon = Icon(Icons.cloud_outlined, color: Color(0xff98e9cf));
    if (MediaQuery.sizeOf(context).width < 390 ||
        MediaQuery.textScalerOf(context).scale(14) > 16) {
      return IconButton(tooltip: 'FIU weather', icon: icon, onPressed: open);
    }
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: Colors.white),
      onPressed: open,
      icon: icon,
      label: const Text('Weather'),
    );
  }
}

class WeatherPanel extends StatefulWidget {
  const WeatherPanel({super.key, required this.profile, this.reader});
  final String profile;
  final Future<CampusWeather> Function()? reader;

  @override
  State<WeatherPanel> createState() => _WeatherPanelState();
}

class _WeatherPanelState extends State<WeatherPanel> {
  CampusWeather? value;
  bool loading = true;
  Timer? expiry;
  http.Client? request;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    expiry?.cancel();
    request?.close();
    request = null;
    super.dispose();
  }

  Future<void> _read() async {
    expiry?.cancel();
    CampusWeather? data;
    try {
      final reader = widget.reader;
      if (reader != null) {
        data = await reader();
      } else {
        final client = http.Client();
        request = client;
        data = await fetchCampusWeather(client);
      }
    } catch (_) {
      data = null;
    } finally {
      request?.close();
      request = null;
    }
    if (!mounted) {
      return;
    }
    if (data != null) {
      final remaining = data.expires.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        data = null;
      } else {
        expiry = Timer(remaining, () {
          if (mounted) {
            setState(() => value = null);
          }
        });
      }
    }
    setState(() {
      loading = false;
      value = data;
    });
  }

  void reload() {
    if (loading) {
      return;
    }
    setState(() {
      loading = true;
      value = null;
    });
    _read();
  }

  IconData symbol(CampusWeather weather) => switch (weather.sky) {
    Sky.clear || Sky.mostlyClear =>
      weather.day ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
    Sky.partlyCloudy || Sky.overcast => Icons.cloud_outlined,
    Sky.fog => Icons.blur_on,
    Sky.drizzle || Sky.rain || Sky.showers => Icons.water_drop_outlined,
    Sky.snow || Sky.freezing => Icons.ac_unit,
    Sky.storm => Icons.flash_on,
    Sky.unknown => Icons.help_outline,
  };

  Future<void> link(String url) async {
    try {
      if (await launchUrl(Uri.parse(url))) {
        return;
      }
    } catch (_) {
      // Allow the source URL to be copied if no browser is available.
    }
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: SelectableText(url),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget report(CampusWeather data) {
    final note = data.guidance(widget.profile);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(symbol(data), size: 38, color: const Color(0xff9ae7d2)),
                  Text(
                    '${data.temperature.toStringAsFixed(1)} °C',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 33,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                data.condition,
                style: const TextStyle(color: Colors.white, fontSize: 20),
              ),
              const SizedBox(height: 10),
              Text(
                'Model estimate · ${data.localClock(data.atUtc)} campus time',
                style: const TextStyle(color: Color(0xffcdf1eb)),
              ),
            ],
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xfffff3d3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                note,
                style: const TextStyle(color: Color(0xff684000), height: 1.35),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Chance of precipitation',
          style: TextStyle(
            color: _navy,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (data.outlook.isEmpty)
          const Text('Hourly forecast unavailable.')
        else
          for (final window in data.outlook)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${data.localClock(window.endUtc.subtract(const Duration(hours: 1)))} – ${data.localClock(window.endUtc)}',
                    ),
                  ),
                  if (window.percent != null)
                    Expanded(
                      flex: 2,
                      child: ExcludeSemantics(
                        child: LinearProgressIndicator(
                          minHeight: 7,
                          value: window.percent! / 100,
                          color: _teal,
                          backgroundColor: const Color(0xffe0eeeb),
                        ),
                      ),
                    ),
                  const SizedBox(width: 12),
                  Text(
                    window.percent == null ? '—' : '${window.percent}%',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 8),
        const Text(
          'Local conditions may vary. Weather does not change route selection.',
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => link('https://open-meteo.com/'),
              child: const Text('Weather by Open-Meteo'),
            ),
            TextButton(
              onPressed: () =>
                  link('https://creativecommons.org/licenses/by/4.0/'),
              child: const Text('CC BY 4.0'),
            ),
          ],
        ),
        const Text(
          'Weather codes shown as labels and icons. Values rounded for display.',
          style: TextStyle(fontSize: 12, color: Color(0xff425f64)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reading = value;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'FIU weather',
                    style: TextStyle(
                      color: _navy,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close weather',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: _navy),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (loading) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              const Text('Checking campus weather…'),
            ] else if (reading == null)
              const Text(
                'Weather unavailable or out of date. You can still plan a route.',
              )
            else
              report(reading),
            const SizedBox(height: 14),
            if (!loading)
              OutlinedButton.icon(
                key: const ValueKey('weather-reload'),
                onPressed: reload,
                icon: const Icon(Icons.refresh),
                label: Text(
                  reading == null ? 'Try weather again' : 'Refresh weather',
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Uses the FIU campus location. Your GPS position and mobility profile stay on this device for this check.',
              style: TextStyle(fontSize: 12, color: Color(0xff425f64)),
            ),
          ],
        ),
      ),
    );
  }
}
