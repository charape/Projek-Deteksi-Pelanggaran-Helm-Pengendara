import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';

class _CityWeatherPreset {
  final String name;
  final double lat;
  final double lon;
  final int temp;
  final int hum;
  final int wind;
  final int feels;
  final String descId;
  final String descEn;
  final String kind; // 'cloudy' | 'rain' | 'clear'

  const _CityWeatherPreset({
    required this.name,
    required this.lat,
    required this.lon,
    required this.temp,
    required this.hum,
    required this.wind,
    required this.feels,
    required this.descId,
    required this.descEn,
    required this.kind,
  });
}

/// Widget Cuaca Beranda 1:1 selaras template HTML CekHelm (Gradient card + Kota ↻ + Refresh + Expandable 5 jam).
class MalangWeatherCard extends StatefulWidget {
  const MalangWeatherCard({super.key});

  @override
  State<MalangWeatherCard> createState() => _MalangWeatherCardState();
}

class _MalangWeatherCardState extends State<MalangWeatherCard> {
  static const List<_CityWeatherPreset> _cities = [
    _CityWeatherPreset(
      name: 'Malang',
      lat: -7.98,
      lon: 112.63,
      temp: 24,
      hum: 90,
      wind: 3,
      feels: 25,
      descId: 'Berawan',
      descEn: 'Cloudy',
      kind: 'cloudy',
    ),
    _CityWeatherPreset(
      name: 'Ngawi',
      lat: -7.40,
      lon: 111.45,
      temp: 28,
      hum: 76,
      wind: 9,
      feels: 30,
      descId: 'Cerah Berawan',
      descEn: 'Partly Cloudy',
      kind: 'cloudy',
    ),
    _CityWeatherPreset(
      name: 'Yogyakarta',
      lat: -7.80,
      lon: 110.36,
      temp: 26,
      hum: 84,
      wind: 6,
      feels: 28,
      descId: 'Hujan Ringan',
      descEn: 'Light Rain',
      kind: 'rain',
    ),
    _CityWeatherPreset(
      name: 'Surabaya',
      lat: -7.25,
      lon: 112.75,
      temp: 30,
      hum: 72,
      wind: 11,
      feels: 33,
      descId: 'Cerah',
      descEn: 'Clear',
      kind: 'clear',
    ),
    _CityWeatherPreset(
      name: 'Jakarta',
      lat: -6.20,
      lon: 106.85,
      temp: 29,
      hum: 78,
      wind: 8,
      feels: 32,
      descId: 'Berawan',
      descEn: 'Cloudy',
      kind: 'cloudy',
    ),
  ];

  int _cityIndex = 0;
  bool _expanded = false;
  bool _refreshing = false;
  late int _tempC;
  late int _humidity;
  late int _windKmh;
  late int _feelsLike;
  late String _descId;
  late String _descEn;
  late String _kind;

  @override
  void initState() {
    super.initState();
    _applyPreset(_cities[0]);
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (!isTest) {
      _fetchLiveWeather();
    }
  }

  void _applyPreset(_CityWeatherPreset c) {
    _tempC = c.temp;
    _humidity = c.hum;
    _windKmh = c.wind;
    _feelsLike = c.feels;
    _descId = c.descId;
    _descEn = c.descEn;
    _kind = c.kind;
  }

  void _cycleCity() {
    setState(() {
      _cityIndex = (_cityIndex + 1) % _cities.length;
      _applyPreset(_cities[_cityIndex]);
    });
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (!isTest) {
      _fetchLiveWeather();
    }
  }

  Future<void> _fetchLiveWeather() async {
    if (_refreshing) return;
    final city = _cities[_cityIndex];
    setState(() => _refreshing = true);
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=${city.lat}&longitude=${city.lon}'
        '&current=temperature_2m,relative_humidity_2m,apparent_temperature,wind_speed_10m,weather_code',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200 && mounted) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final cur = data['current'] as Map<String, dynamic>?;
        if (cur != null) {
          final code = (cur['weather_code'] as num?)?.toInt() ?? 2;
          setState(() {
            _tempC = (cur['temperature_2m'] as num?)?.round() ?? _tempC;
            _humidity =
                (cur['relative_humidity_2m'] as num?)?.round() ?? _humidity;
            _windKmh = (cur['wind_speed_10m'] as num?)?.round() ?? _windKmh;
            _feelsLike =
                (cur['apparent_temperature'] as num?)?.round() ?? _feelsLike;
            if (code >= 61) {
              _descId = 'Hujan';
              _descEn = 'Rain';
              _kind = 'rain';
            } else if (code >= 45) {
              _descId = 'Berkabut';
              _descEn = 'Misty';
              _kind = 'cloudy';
            } else if (code >= 2) {
              _descId = 'Berawan';
              _descEn = 'Cloudy';
              _kind = 'cloudy';
            } else {
              _descId = 'Cerah';
              _descEn = 'Clear';
              _kind = 'clear';
            }
          });
        }
      }
    } catch (_) {
      // Offline fallback tetap terjaga.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    AppPresetPalette palette;
    try {
      palette = context.watch<ThemeProvider>().palette;
    } catch (_) {
      palette = AppTheme.paletteOf(AppThemePreset.emeraldPorcelain);
    }
    final city = _cities[_cityIndex];
    final desc = strings.isEn ? _descEn : _descId;
    final baseHour = DateTime.now().hour;
    const hourlyOffsets = [0, -1, -1, -2, -2];

    return Container(
      decoration: BoxDecoration(
        gradient: palette.weatherGradient(isDark),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Orb cahaya halus di pojok kanan atas (selaras .weather-card::after)
          Positioned(
            top: -45,
            right: -35,
            child: IgnorePointer(
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.18),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          LucideIcons.mapPin,
                                          size: 11,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          city.name,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Flexible(
                                    child: Text(
                                      _expanded
                                          ? (strings.isEn ? 'Hide' : 'Sembunyikan')
                                          : (strings.isEn
                                              ? 'Tap details'
                                              : 'Ketuk detail'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '$_tempC°',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.w800,
                                      height: 1.0,
                                      letterSpacing: -0.8,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      desc,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.84),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 10,
                                runSpacing: 4,
                                children: [
                                  _MetricPill(
                                    icon: LucideIcons.droplets,
                                    text: '$_humidity%',
                                  ),
                                  _MetricPill(
                                    icon: LucideIcons.wind,
                                    text: '$_windKmh km/j',
                                  ),
                                  _MetricPill(
                                    icon: LucideIcons.thermometer,
                                    text: '$_feelsLike°C',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _WeatherGlyph(kind: _kind, isDark: isDark),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _cycleCity,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      strings.isEn ? 'City ↻' : 'Kota ↻',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _fetchLiveWeather,
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: _refreshing
                                        ? const Padding(
                                            padding: EdgeInsets.all(5),
                                            child: CircularProgressIndicator(
                                              strokeWidth: 1.8,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            LucideIcons.refreshCw,
                                            size: 12,
                                            color: Colors.white,
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    AnimatedCrossFade(
                      firstChild: const SizedBox.shrink(),
                      secondChild: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          children: [
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 0; i < hourlyOffsets.length; i++)
                                  Expanded(
                                    child: Container(
                                      margin: EdgeInsets.only(
                                        right: i < hourlyOffsets.length - 1 ? 6 : 0,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            '${((baseHour + i + 1) % 24).toString().padLeft(2, '0')}:00',
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.8),
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${_tempC + hourlyOffsets[i]}°',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      crossFadeState: _expanded
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      duration: const Duration(milliseconds: 240),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetricPill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: Colors.white.withValues(alpha: 0.82)),
        const SizedBox(width: 3),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _WeatherGlyph extends StatelessWidget {
  final String kind;
  final bool isDark;

  const _WeatherGlyph({required this.kind, required this.isDark});

  @override
  Widget build(BuildContext context) {
    if (kind == 'rain') {
      return const SizedBox(
        width: 48,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(LucideIcons.cloudRain, size: 38, color: Color(0xFF93C5FD)),
          ],
        ),
      );
    }
    if (kind == 'clear') {
      return SizedBox(
        width: 48,
        height: 44,
        child: Icon(
          isDark ? LucideIcons.moonStar : LucideIcons.sun,
          size: 36,
          color: const Color(0xFFFDE68A),
        ),
      );
    }
    return SizedBox(
      width: 48,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: 4,
            top: 2,
            child: Icon(
              isDark ? LucideIcons.moon : LucideIcons.sun,
              size: 20,
              color: const Color(0xFFFBBF24),
            ),
          ),
          const Positioned(
            left: 4,
            bottom: 2,
            child: Icon(
              LucideIcons.cloud,
              size: 32,
              color: Color(0xFFF1F5F9),
            ),
          ),
        ],
      ),
    );
  }
}
