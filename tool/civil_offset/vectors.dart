import 'dart:convert';
import 'dart:io';
import 'dart:math';

const vectorsPath = 'test/civil_offset/vectors.json';

const _sunriseAltitude = -0.833;
const _fajrAltitude = -18.0;
const _ishaAltitude = -17.0;
const _asrShadow = 1;
const _passes = 10;

class _Place {
  final String name;
  final double latitude;
  final double longitude;
  final Map<String, Duration> offsets;

  const _Place(this.name, this.latitude, this.longitude, this.offsets);
}

const _places = [
  _Place('Apia', -13.8333, -171.7500, {
    '2026-01-01': Duration(hours: 13),
    '2026-06-21': Duration(hours: 13),
  }),
  _Place('Nukualofa', -21.1393, -175.2049, {
    '2026-01-01': Duration(hours: 13),
    '2026-06-21': Duration(hours: 13),
  }),
  _Place('Kiritimati', 1.8721, -157.4278, {
    '2026-01-01': Duration(hours: 14),
    '2026-06-21': Duration(hours: 14),
  }),
  _Place('Chatham', -43.9500, -176.5500, {
    '2026-02-19': Duration(hours: 13, minutes: 45),
    '2026-02-20': Duration(hours: 13, minutes: 45),
    '2026-02-21': Duration(hours: 13, minutes: 45),
    '2026-07-01': Duration(hours: 12, minutes: 45),
  }),
  _Place('Suva', -18.1416, 178.4419, {
    '2026-09-19': Duration(hours: 12),
    '2026-09-20': Duration(hours: 12),
    '2026-09-21': Duration(hours: 12),
  }),
  _Place('Taveuni', -16.8500, -179.9700, {
    '2026-04-15': Duration(hours: 12),
    '2026-04-16': Duration(hours: 12),
    '2026-04-17': Duration(hours: 12),
    '2026-09-01': Duration(hours: 12),
    '2026-09-02': Duration(hours: 12),
    '2026-09-03': Duration(hours: 12),
  }),
  _Place('Adak', 51.8800, -176.6581, {
    '2026-02-22': Duration(hours: -10),
    '2026-02-23': Duration(hours: -10),
    '2026-02-24': Duration(hours: -10),
  }),
  _Place('Shemya', 52.7233, 174.1130, {
    '2026-03-07': Duration(hours: -10),
    '2026-03-08': Duration(hours: -9),
    '2026-10-31': Duration(hours: -9),
    '2026-11-01': Duration(hours: -10),
  }),
  _Place('Attu', 52.9000, 172.9000, {
    '2026-08-15': Duration(hours: -9),
  }),
  _Place('Midway', 28.2072, -177.3735, {
    '2026-02-01': Duration(hours: -11),
    '2026-02-02': Duration(hours: -11),
  }),
  _Place('Honolulu', 21.3069, -157.8583, {
    '2026-02-01': Duration(hours: -10),
  }),
  _Place('Auckland', -36.8485, 174.7633, {
    '2026-01-01': Duration(hours: 13),
    '2026-06-21': Duration(hours: 12),
  }),
  _Place('London', 51.5074, -0.1278, {
    '2026-01-01': Duration(),
    '2026-04-15': Duration(hours: 1),
  }),
  _Place('NewYork', 40.7128, -74.0060, {
    '2026-01-01': Duration(hours: -5),
    '2026-06-21': Duration(hours: -4),
  }),
];

double _sin(double degrees) => sin(degrees * pi / 180);
double _cos(double degrees) => cos(degrees * pi / 180);
double _tan(double degrees) => tan(degrees * pi / 180);
double _degrees(double radians) => radians * 180 / pi;

/// Declination in degrees and equation of time in minutes, from the solar
/// calculator of the NOAA Global Monitoring Laboratory
({double declination, double equationOfTime}) _sun(DateTime utc) {
  final t =
      (utc.millisecondsSinceEpoch / 86400000 + 2440587.5 - 2451545) / 36525;
  final meanLongitude = 280.46646 + t * (36000.76983 + 0.0003032 * t);
  final meanAnomaly = 357.52911 + t * (35999.05029 - 0.0001537 * t);
  final eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  final center =
      _sin(meanAnomaly) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
          _sin(2 * meanAnomaly) * (0.019993 - 0.000101 * t) +
          _sin(3 * meanAnomaly) * 0.000289;
  final node = 125.04 - 1934.136 * t;
  final apparentLongitude =
      meanLongitude + center - 0.00569 - 0.00478 * _sin(node);
  final arcSeconds = 21.448 - t * (46.815 + t * (0.00059 - 0.001813 * t));
  final obliquity = 23 + (26 + arcSeconds / 60) / 60 + 0.00256 * _cos(node);
  final y = pow(_tan(obliquity / 2), 2);
  final equation = y * _sin(2 * meanLongitude) -
      2 * eccentricity * _sin(meanAnomaly) +
      4 * eccentricity * y * _sin(meanAnomaly) * _cos(2 * meanLongitude) -
      0.5 * y * y * _sin(4 * meanLongitude) -
      1.25 * eccentricity * eccentricity * _sin(2 * meanAnomaly);
  return (
    declination: _degrees(asin(_sin(obliquity) * _sin(apparentLongitude))),
    equationOfTime: 4 * _degrees(equation)
  );
}

DateTime _addMinutes(DateTime time, double minutes) => time.add(
    Duration(milliseconds: (minutes * Duration.millisecondsPerMinute).round()));

DateTime _noonOn(DateTime localMidnight, double longitude, Duration offset) {
  var noon = localMidnight.add(Duration(hours: 12));
  for (var pass = 0; pass < _passes; pass++) {
    final localMinutes = 720 -
        4 * longitude -
        _sun(noon).equationOfTime +
        offset.inMicroseconds / Duration.microsecondsPerMinute;
    noon = _addMinutes(localMidnight, localMinutes % Duration.minutesPerDay);
  }
  return noon;
}

DateTime _crossing(DateTime noon, double latitude, bool afterNoon,
    double Function(double declination) altitude) {
  final equationAtNoon = _sun(noon).equationOfTime;
  var time = noon;
  for (var pass = 0; pass < _passes; pass++) {
    final sun = _sun(time);
    final hourAngle = _degrees(acos((_sin(altitude(sun.declination)) -
            _sin(latitude) * _sin(sun.declination)) /
        (_cos(latitude) * _cos(sun.declination))));
    time = _addMinutes(noon,
        (afterNoon ? 4 : -4) * hourAngle + equationAtNoon - sun.equationOfTime);
  }
  return time;
}

String _instant(DateTime utc) => '${utc.toIso8601String().substring(0, 19)}Z';

Map<String, Object> _vector(_Place place, String date, Duration offset) {
  final noon = _noonOn(DateTime.parse('${date}T00:00:00Z').subtract(offset),
      place.longitude, offset);
  DateTime at(double Function(double) altitude, bool afterNoon) =>
      _crossing(noon, place.latitude, afterNoon, altitude);
  return {
    'place': place.name,
    'latitude': place.latitude,
    'longitude': place.longitude,
    'date': date,
    'civilOffsetSeconds': offset.inSeconds,
    'expected': {
      'fajr': _instant(at((_) => _fajrAltitude, false)),
      'sunrise': _instant(at((_) => _sunriseAltitude, false)),
      'dhuhr': _instant(noon),
      'asr': _instant(at(
          (declination) => _degrees(atan(
              1 / (_asrShadow + _tan((place.latitude - declination).abs())))),
          true)),
      'maghrib': _instant(at((_) => _sunriseAltitude, true)),
      'isha': _instant(at((_) => _ishaAltitude, true)),
    },
  };
}

void main() {
  final vectors = {
    'output': 'UTC',
    'fajrAngle': -_fajrAltitude,
    'ishaAngle': -_ishaAltitude,
    'cases': [
      for (final place in _places)
        for (final MapEntry(key: date, value: offset) in place.offsets.entries)
          _vector(place, date, offset),
    ],
  };
  File(vectorsPath)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('${JsonEncoder.withIndent('  ').convert(vectors)}\n');
}
