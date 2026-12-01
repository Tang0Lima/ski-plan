import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ski_planer/data.dart';
import 'package:ski_planer/models.dart';
import 'package:ski_planer/scoring.dart';

SkiArea _area({double km = 100, int mx = 2500, bool glacier = false}) => SkiArea.fromJson({
      'id': 'x',
      'n': 'Testgebiet',
      'c': 'AT',
      'r': 'Tyrol',
      'lat': 47.0,
      'lon': 11.0,
      'bb': [46.9, 10.9, 47.1, 11.1],
      'km': km,
      'ke': km / 3,
      'ki': km / 3,
      'ka': km / 3,
      'li': 20,
      'mn': 1200,
      'mx': mx,
      if (glacier) 'gl': true,
    });

ElevWx _elev(DateTime start, {double depth = 120, double snow = 0, double sun = 6, int ele = 2000}) => ElevWx(
      elevation: ele,
      snowDepthCm: depth,
      tempNow: -3,
      days: [
        for (var i = -3; i < 10; i++)
          DayWx(
            date: start.add(Duration(days: i)),
            code: 0,
            tMax: -2,
            tMin: -8,
            snowCm: snow,
            precipMm: 0,
            sunH: sun,
            windMax: 15,
            gustMax: 25,
          ),
      ],
    );

void main() {
  test('Wochenende', () {
    expect(AppState.weekendDays(DateTime(2026, 12, 1)), [DateTime(2026, 12, 5), DateTime(2026, 12, 6)]);
    expect(AppState.weekendDays(DateTime(2026, 12, 5)), [DateTime(2026, 12, 5), DateTime(2026, 12, 6)]);
    expect(AppState.weekendDays(DateTime(2026, 12, 6)), [DateTime(2026, 12, 6)]);
  });

  test('Saison', () {
    final s = typicalSeason(_area(mx: 2600));
    expect(s.contains(DateTime(2026, 12, 20)), true);
    expect(s.contains(DateTime(2027, 2, 1)), true);
    expect(s.contains(DateTime(2026, 10, 10)), false);
    expect(typicalSeason(_area(glacier: true)).contains(DateTime(2026, 10, 10)), true);
  });

  test('Score: gute vs. schlechte Bedingungen', () {
    final today = DateTime(2027, 1, 13);
    final days = AppState.weekendDays(today);
    final a = _area();
    final good = AreaWx(
      top: _elev(today, depth: 150, snow: 8, sun: 7),
      base: _elev(today, depth: 60, sun: 7, ele: 1200),
      fetched: today,
    );
    final bad = AreaWx(
      top: _elev(today, depth: 10, snow: 0, sun: 0.5),
      base: _elev(today, depth: 0, sun: 0.5, ele: 1200),
      fetched: today,
    );
    final g = computeScore(a, good, days)!;
    final b = computeScore(a, bad, days)!;
    expect(g.total, greaterThan(70));
    expect(b.total, lessThan(40));
    expect(openInfo(a, good, days).state, OpenState.likely);
    expect(rankValue(80, 120, null, true), closeTo(74, 0.01));
  });

  test('Suche normalisiert Umlaute', () {
    final a = SkiArea.fromJson({'id': 's', 'n': 'Sölden', 'lat': 47.0, 'lon': 11.0, 'km': 140});
    expect(a.matches('soelden'), true);
    expect(a.matches('Söl'), true);
    expect(distKm(const LatLng(47, 11), const LatLng(48, 11)), closeTo(111.2, 0.5));
  });
}
