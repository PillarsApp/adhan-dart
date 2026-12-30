import 'dart:convert';
import 'dart:io';

import 'package:adhan/adhan.dart';
import 'package:adhan/src/internal/astronomical.dart';
import 'package:test/test.dart';

import '../../tool/civil_offset/vectors.dart' show vectorsPath;
import '../../tool/parity/grid.dart' show dayLabel, days2026, prayerNames;

const _tolerance = Duration(seconds: 30);
const _asrTolerance = Duration(minutes: 3);
const _dayLengthTolerance = Duration(minutes: 5);

CalculationParameters _parameters(HourAngleCorrection correction,
        {Duration? civilOffset}) =>
    CalculationParameters(
        fajrAngle: 18,
        ishaAngle: 17,
        rounding: Rounding.none,
        hourAngleCorrection: correction,
        civilOffset: civilOffset);

List<DateTime> _six(PrayerTimes times) => [
      times.fajr,
      times.sunrise,
      times.dhuhr,
      times.asr,
      times.maghrib,
      times.isha
    ];

DateComponents _date(DateTime day) =>
    DateComponents(day.year, day.month, day.day);

class _Vector {
  final String place;
  final Coordinates coordinates;
  final DateTime day;
  final Duration civilOffset;
  final List<DateTime> expected;

  _Vector(Map<String, dynamic> json)
      : place = json['place'] as String,
        coordinates = Coordinates(
            json['latitude'] as double, json['longitude'] as double),
        day = DateTime.parse('${json['date']}T00:00:00Z'),
        civilOffset = Duration(seconds: json['civilOffsetSeconds'] as int),
        expected = [
          for (final prayer in prayerNames)
            DateTime.parse((json['expected'] as Map)[prayer] as String)
        ];

  PrayerTimes times(HourAngleCorrection correction) => PrayerTimes.utc(
      coordinates,
      _date(day),
      _parameters(correction, civilOffset: civilOffset));

  String get label => '$place on ${dayLabel(day)}';
}

void main() {
  final vectors = [
    for (final json in (jsonDecode(File(vectorsPath).readAsStringSync())
        as Map<String, dynamic>)['cases'] as List)
      _Vector(json as Map<String, dynamic>)
  ];

  for (final correction in HourAngleCorrection.values) {
    group(correction.name, () {
      for (final vector in vectors) {
        test('${vector.label} gives the NOAA times of the local date', () {
          final times = vector.times(correction);
          final actual = _six(times);
          for (final (index, prayer) in prayerNames.indexed) {
            expect(actual[index].difference(vector.expected[index]).abs(),
                lessThanOrEqualTo(prayer == 'asr' ? _asrTolerance : _tolerance),
                reason: '$prayer ${actual[index]}');
          }
          expect(dayLabel(times.dhuhr.add(vector.civilOffset)),
              dayLabel(vector.day));
          expect(times.fajr.isBefore(times.sunrise), isTrue);
        });
      }

      test('consecutive dates are 24 hours apart with one night between', () {
        var pairs = 0;
        for (var i = 1; i < vectors.length; i++) {
          final (first, second) = (vectors[i - 1], vectors[i]);
          if (first.place != second.place ||
              second.day.difference(first.day) != Duration(days: 1)) {
            continue;
          }
          pairs++;
          final today = first.times(correction);
          final tomorrow = second.times(correction);
          for (final (index, time) in _six(tomorrow).indexed) {
            expect(
                (time.difference(_six(today)[index]) - Duration(days: 1)).abs(),
                lessThanOrEqualTo(_dayLengthTolerance),
                reason: '${second.label} ${prayerNames[index]}');
          }
          final sunnah = SunnahTimes(today);
          expect(sunnah.middleOfTheNight.isAfter(today.isha), isTrue,
              reason: first.label);
          expect(sunnah.lastThirdOfTheNight.isBefore(tomorrow.fajr), isTrue,
              reason: first.label);
        }
        expect(pairs, 13);
      });

      test('ordinary places and a clock far from the place do not change', () {
        for (final (place, coordinates, offsets) in [
          ('Honolulu', Coordinates(21.3069, -157.8583), [-10]),
          ('Auckland', Coordinates(-36.8485, 174.7633), [12, 13]),
          ('London', Coordinates(51.5074, -0.1278), [0, 1]),
          ('Western China', Coordinates(39.7, 73.5), [8]),
          ('New York', Coordinates(40.7128, -74.0060), [-5, -4, 9]),
        ]) {
          for (final day in days2026) {
            final unset = _six(PrayerTimes.utc(
                coordinates, _date(day), _parameters(correction)));
            for (final hours in offsets) {
              expect(
                  _six(PrayerTimes.utc(
                      coordinates,
                      _date(day),
                      _parameters(correction,
                          civilOffset: Duration(hours: hours)))),
                  unset,
                  reason: '$place at $hours h on ${dayLabel(day)}');
            }
          }
        }
      });

      for (final polar in [
        PolarCircleResolution.aqrabBalad,
        PolarCircleResolution.aqrabYaum
      ]) {
        test('${polar.name} keeps the local date of a polar night', () {
          final parameters =
              _parameters(correction, civilOffset: Duration(hours: 12))
                ..polarCircleResolution = polar;
          final times = PrayerTimes.utc(Coordinates(71.2, -179.5),
              DateComponents(2026, 12, 21), parameters);
          expect(dayLabel(times.dhuhr.add(Duration(hours: 12))), '2026-12-21');
        });
      }
    });
  }

  test('local noon needs a clock within 4 hours of the longitude', () {
    for (final (seconds, longitude, noon) in [
      (14399, 0.0, 0.5 - 14399 / 86400),
      (14400, 0.0, 0.5 - 14400 / 86400),
      (14401, 0.0, null),
      (-14399, 0.0, 0.5 + 14399 / 86400),
      (-14400, 0.0, 0.5 + 14400 / 86400),
      (-14401, 0.0, null),
      (-34201, 157.5, 0.5 + 34201 / 86400),
      (-34200, 157.5, 0.5 + 34200 / 86400),
      (-34199, 157.5, null),
      (45, 0.0, 0.5 - 45 / 86400),
      (86399, 0.0, 0.5 - 86399 / 86400),
      (86400, 0.0, null),
      (-86400, 0.0, null),
      (864000, 0.0, null),
    ]) {
      expect(
          Astronomical.civilNoon(Duration(seconds: seconds), longitude), noon,
          reason: '$seconds s at $longitude');
    }
    expect(Astronomical.civilNoon(null, 0), isNull);
  });
}
