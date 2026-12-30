# Civil offset tools

Run from the repository root.

- `dart run tool/civil_offset/vectors.dart` writes `test/civil_offset/vectors.json`: the six times of a local date, with Fajr at 18 degrees, Isha at 17 and the Shafi Asr, for places near the International Date Line and four ordinary cities. It computes them from the solar equations of the [NOAA solar calculator](https://gml.noaa.gov/grad/solcalc/) and does not import this library. adhan-swift reads the same file at `Tests/Resources/civil_offset/vectors.json`, so copy it there after a change.

The tests allow 30 seconds, because the library stops correcting an hour angle once a pass moves it by 0.01 of a day or less, and 3 minutes for Asr, because the library takes the Asr shadow from the sun's declination at 0h UTC rather than at Asr. Unset, `civilOffset` gives differences of the same kind at places it does not move.
