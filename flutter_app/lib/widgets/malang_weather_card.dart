import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../providers/locale_provider.dart';

class _HourlyWeatherPoint {
  final String hourLabel;
  final int tempC;
  final int weatherCode;

  const _HourlyWeatherPoint({
    required this.hourLabel,
    required this.tempC,
    required this.weatherCode,
  });
}

/// Widget Cuaca Malang (suhu, kelembapan, angin, expandable prakiraan per jam).
class MalangWeatherCard extends StatefulWidget {
  const MalangWeatherCard({super.key});

  @override
  State<MalangWeatherCard> createState() => _MalangWeatherCardState();
}

class _MalangWeatherCardState extends State<MalangWeatherCard> {
  bool _expanded = false;
  int _tempC = 25;
  int _humidity = 72;
  int _windKmh = 11;
  int _weatherCode = 2;
  List<_HourlyWeatherPoint> _hourly = const [
    _HourlyWeatherPoint(hourLabel: '09:00', tempC: 24, weatherCode: 1),
    _HourlyWeatherPoint(hourLabel: '12:00', tempC: 28, weatherCode: 2),
    _HourlyWeatherPoint(hourLabel: '15:00', tempC: 27, weatherCode: 3),
    _HourlyWeatherPoint(hourLabel: '18:00', tempC: 24, weatherCode: 2),
    _HourlyWeatherPoint(hourLabel: '21:00', tempC: 22, weatherCode: 1),
  ];

  @override
  void initState() {
    super.initState();
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (!isTest) {
      _fetchMalangWeather();
    }
  }

  Future<void> _fetchMalangWeather() async {
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=-7.9839&longitude=112.6214'
        '&current=temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code'
        '&hourly=temperature_2m,weather_code'
        '&timezone=Asia%2FJakarta&forecast_days=1',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200 || !mounted) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final current = data['current'] as Map<String, dynamic>?;
      final hourly = data['hourly'] as Map<String, dynamic>?;

      final parsedHourly = <_HourlyWeatherPoint>[];
      if (hourly != null) {
        final times = (hourly['time'] as List<dynamic>?) ?? const [];
        final temps = (hourly['temperature_2m'] as List<dynamic>?) ?? const [];
        final codes = (hourly['weather_code'] as List<dynamic>?) ?? const [];
        final nowHour = DateTime.now().hour;
        for (var i = 0; i < times.length && parsedHourly.length < 6; i++) {
          final ts = times[i].toString();
          final parts = ts.split('T');
          if (parts.length < 2) continue;
          final hh = int.tryParse(parts[1].substring(0, 2)) ?? 0;
          if (hh >= nowHour && (hh - nowHour) % 2 == 0) {
            parsedHourly.add(
              _HourlyWeatherPoint(
                hourLabel: parts[1].substring(0, 5),
                tempC: i < temps.length ? (temps[i] as num).round() : 25,
                weatherCode: i < codes.length ? (codes[i] as num).toInt() : 2,
              ),
            );
          }
        }
      }

      if (!mounted) return;
      setState(() {
        if (current != null) {
          _tempC = (current['temperature_2m'] as num?)?.round() ?? _tempC;
          _humidity =
              (current['relative_humidity_2m'] as num?)?.round() ?? _humidity;
          _windKmh = (current['wind_speed_10m'] as num?)?.round() ?? _windKmh;
          _weatherCode =
              (current['weather_code'] as num?)?.toInt() ?? _weatherCode;
        }
        if (parsedHourly.isNotEmpty) {
          _hourly = parsedHourly;
        }
      });
    } catch (_) {
      // Tetap gunakan data bawaan Malang yang nyaman dibaca saat offline.
    }
  }

  IconData _iconForCode(int code) {
    if (code == 0 || code == 1) return LucideIcons.sun;
    if (code <= 3) return LucideIcons.cloudSun;
    if (code >= 51 && code <= 82) return LucideIcons.cloudRain;
    if (code >= 95) return LucideIcons.cloudLightning;
    return LucideIcons.cloud;
  }

  String _labelForCode(int code, bool isEn) {
    if (code == 0 || code == 1) return isEn ? 'Clear Sky' : 'Cerah';
    if (code <= 3) return isEn ? 'Partly Cloudy' : 'Cerah Berawan';
    if (code >= 51 && code <= 82) return isEn ? 'Rainy' : 'Hujan Ringan';
    if (code >= 95) return isEn ? 'Thunderstorm' : 'Hujan Petir';
    return isEn ? 'Cloudy' : 'Berawan';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      _iconForCode(_weatherCode),
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Malang • ${_labelForCode(_weatherCode, strings.isEn)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 10,
                          runSpacing: 2,
                          children: [
                            _WeatherMetaChip(
                              icon: LucideIcons.droplets,
                              text: '$_humidity%',
                            ),
                            _WeatherMetaChip(
                              icon: LucideIcons.wind,
                              text: '$_windKmh km/j',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '$_tempC°C',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox.shrink(),
                secondChild: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 70,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _hourly.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final pt = _hourly[idx];
                            return Container(
                              width: 62,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.14 : 0.08),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    pt.hourLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10.5,
                                    ),
                                  ),
                                  Icon(
                                    _iconForCode(pt.weatherCode),
                                    size: 16,
                                    color: theme.colorScheme.primary,
                                  ),
                                  Text(
                                    '${pt.tempC}°',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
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
    );
  }
}

class _WeatherMetaChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _WeatherMetaChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
