import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';

// ------------------------------------------------------------------ Saison

class Season {
  final int startMonth, startDay, endMonth, endDay;
  final String label;
  const Season(this.startMonth, this.startDay, this.endMonth, this.endDay, this.label);

  bool contains(DateTime d) {
    final m = d.month, day = d.day;
    int v(int mm, int dd) => (mm < 8 ? mm + 12 : mm) * 100 + dd; // Saison über den Jahreswechsel
    final x = v(m, day);
    return x >= v(startMonth, startDay) && x <= v(endMonth, endDay);
  }

  int get days {
    final s = DateTime(2025, startMonth, startDay);
    final e = DateTime(endMonth < 8 ? 2026 : 2025, endMonth, endDay);
    return e.difference(s).inDays + 1;
  }
}

/// Typische Saison (Schätzung aus Höhe/Gletscher – keine Betreiberangabe).
Season typicalSeason(SkiArea a) {
  final mx = a.maxEle ?? 1500;
  if (a.glacier) return const Season(10, 1, 6, 1, 'Okt – Mai (Gletscher)');
  if (mx >= 2300) return const Season(11, 25, 4, 25, 'Ende Nov – Ende Apr');
  if (mx >= 1600) return const Season(12, 6, 4, 6, 'Anf. Dez – Anf. Apr');
  return const Season(12, 15, 3, 22, 'Mitte Dez – Ende Mär');
}

// ------------------------------------------------------------------ Status

enum OpenState { likely, uncertain, closed, unknown }

class OpenInfo {
  final OpenState state;
  final String label;
  final String detail;
  const OpenInfo(this.state, this.label, this.detail);

  Color color(BuildContext context) {
    switch (state) {
      case OpenState.likely:
        return const Color(0xFF34C759);
      case OpenState.uncertain:
        return const Color(0xFFFF9F0A);
      case OpenState.closed:
        return const Color(0xFFFF3B30);
      case OpenState.unknown:
        return Theme.of(context).colorScheme.outline;
    }
  }
}

OpenInfo openInfo(SkiArea a, AreaWx? wx, List<DateTime> days) {
  final s = typicalSeason(a);
  final inSeason = days.any(s.contains);
  if (!inSeason) {
    return OpenInfo(OpenState.closed, 'Saisonpause', 'Außerhalb der typischen Saison (${s.label})');
  }
  if (wx == null) {
    return const OpenInfo(OpenState.unknown, 'Saison', 'In der typischen Saison – Schneelage noch unbekannt');
  }
  final top = wx.top.snowDepthCm ?? 0;
  final base = wx.base.snowDepthCm ?? 0;
  final fresh = days.isEmpty ? 0.0 : _sumSnow(wx.top, days.first.subtract(const Duration(days: 3)), days.last);
  if (top >= 30 || base >= 15 || (a.glacier && top >= 15) || fresh >= 25) {
    return const OpenInfo(OpenState.likely, 'Wahrscheinlich offen', 'In der Saison und genug Naturschnee laut Modell');
  }
  if (top >= 10 || fresh >= 8) {
    return const OpenInfo(
        OpenState.uncertain, 'Teilweise?', 'Wenig Naturschnee – evtl. nur mit Kunstschnee bzw. teilweise geöffnet');
  }
  return const OpenInfo(
      OpenState.uncertain, 'Fraglich', 'Kaum Naturschnee laut Modell – nur mit Beschneiung möglich, live prüfen');
}

double _sumSnow(ElevWx e, DateTime from, DateTime to) {
  var s = 0.0;
  final f = dayOnly(from), t = dayOnly(to);
  for (final d in e.days) {
    final x = dayOnly(d.date);
    if (!x.isBefore(f) && !x.isAfter(t)) s += d.snowCm;
  }
  return s;
}

// ------------------------------------------------------------------ Score

class Score {
  final double total; // 0..100 (Qualität am Zieltag/Wochenende)
  final double snow, fresh, weather, size; // 0..1
  final double freshCm; // Neuschnee 3 Tage vor dem Termin
  final double snowOnDaysCm; // Schneefall an den Zieltagen
  final double sunH; // Ø Sonnenstunden
  final double tMaxTop;
  final double windTop;
  final double precipBase;
  final List<String> pros;
  final List<String> cons;

  const Score({
    required this.total,
    required this.snow,
    required this.fresh,
    required this.weather,
    required this.size,
    required this.freshCm,
    required this.snowOnDaysCm,
    required this.sunH,
    required this.tMaxTop,
    required this.windTop,
    required this.precipBase,
    required this.pros,
    required this.cons,
  });
}

double _c(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0);

Score? computeScore(SkiArea a, AreaWx? wx, List<DateTime> days) {
  if (wx == null || days.isEmpty) return null;
  final topDays = [for (final d in days) wx.top.day(d)].whereType<DayWx>().toList();
  final baseDays = [for (final d in days) wx.base.day(d)].whereType<DayWx>().toList();
  if (topDays.isEmpty) return null;

  double avg(Iterable<double> xs) => xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;

  final snowTop = wx.top.snowDepthCm ?? 0;
  final snowBase = wx.base.snowDepthCm ?? 0;
  final first = days.first;
  final fresh = _sumSnow(wx.top, first.subtract(const Duration(days: 3)), first.subtract(const Duration(days: 1)));
  final onDays = avg(topDays.map((d) => d.snowCm));
  // bis zum Zieltag erwarteter Schnee (zwischen heute und dem Termin) zählt mit
  final sunH = avg(topDays.map((d) => d.sunH));
  final precip = avg((baseDays.isEmpty ? topDays : baseDays).map((d) => d.precipMm));
  final wind = avg(topDays.map((d) => d.gustMax > 0 ? d.gustMax : d.windMax));
  final tTop = avg(topDays.map((d) => d.tMax));
  final tBase = avg((baseDays.isEmpty ? topDays : baseDays).map((d) => d.tMax));

  final sSnow = _c(snowTop / 120) * 0.6 + _c(snowBase / 50) * 0.4;
  final sFresh = _c(fresh / 30);
  final sunFrac = _c(sunH / 7.5);
  var sWx = 0.65 * sunFrac + 0.35 * (1 - _c(precip / 8));
  if (wind > 70) {
    sWx *= 0.45;
  } else if (wind > 50) {
    sWx *= 0.7;
  } else if (wind > 38) {
    sWx *= 0.88;
  }
  final sSize = _c(math.log(a.km + 1) / math.log(220));

  var tempFactor = 1.0;
  if (tBase > 9) {
    tempFactor *= 0.8;
  } else if (tBase > 5) {
    tempFactor *= 0.92;
  }
  if (tTop > 4) tempFactor *= 0.9;

  final info = openInfo(a, wx, days);
  var openFactor = 1.0;
  if (info.state == OpenState.closed) openFactor = 0.25;
  if (info.state == OpenState.uncertain) openFactor = 0.75;

  var total = 100 * (0.30 * sSnow + 0.15 * sFresh + 0.30 * sWx + 0.25 * sSize) * tempFactor * openFactor;
  total = total.clamp(0.0, 100.0);

  final pros = <String>[];
  final cons = <String>[];
  if (fresh >= 15) pros.add('${fmtNum(fresh)} cm Neuschnee vorher');
  if (sunH >= 5) pros.add('sonnig (Ø ${fmtNum(sunH, 1)} h)');
  if (snowTop >= 100) pros.add('${fmtNum(snowTop)} cm Schnee am Berg');
  if (a.km >= 100) pros.add('großes Gebiet');
  if (a.glacier) pros.add('Gletscher');
  if (sunH < 2 && precip >= 3) cons.add('Niederschlag/Wolken');
  if (wind > 50) cons.add('stürmisch (${fmtNum(wind)} km/h)');
  if (tBase > 7) cons.add('warm im Tal (${fmtNum(tBase)} °C)');
  if (snowTop < 30 && snowBase < 15) cons.add('wenig Naturschnee');
  if (info.state == OpenState.closed) cons.add('Saisonpause');

  return Score(
    total: total,
    snow: sSnow,
    fresh: sFresh,
    weather: sWx,
    size: sSize,
    freshCm: fresh,
    snowOnDaysCm: onDays,
    sunH: sunH,
    tMaxTop: tTop,
    windTop: wind,
    precipBase: precip,
    pros: pros,
    cons: cons,
  );
}

/// Ranking-Wert inkl. Anfahrt: jede 20 min Fahrt kostet einen Punkt.
double rankValue(double score, int? travelMin, double? airKm, bool considerTravel) {
  if (!considerTravel) return score;
  final m = travelMin?.toDouble() ?? (airKm == null ? 0 : airKm * 1.25);
  return score - m / 20.0;
}

Color scoreColor(double? s) {
  if (s == null) return const Color(0xFF8E8E93);
  if (s >= 70) return const Color(0xFF30B158);
  if (s >= 55) return const Color(0xFF8CC63F);
  if (s >= 40) return const Color(0xFFFFB020);
  if (s >= 25) return const Color(0xFFFF8A3D);
  return const Color(0xFFFF453A);
}

// ------------------------------------------------------------------ Wettercodes (WMO)

IconData wxIcon(int code) {
  if (code == 0) return Icons.wb_sunny_rounded;
  if (code <= 2) return Icons.wb_cloudy_outlined;
  if (code == 3) return Icons.cloud_rounded;
  if (code == 45 || code == 48) return Icons.foggy;
  if (code >= 71 && code <= 77 || code == 85 || code == 86) return Icons.ac_unit_rounded;
  if (code >= 95) return Icons.thunderstorm_rounded;
  if (code >= 51) return Icons.water_drop_rounded;
  return Icons.cloud_queue_rounded;
}

Color wxColor(int code) {
  if (code == 0) return const Color(0xFFFFB000);
  if (code <= 2) return const Color(0xFFF2A900);
  if (code >= 71 && code <= 77 || code == 85 || code == 86) return const Color(0xFF64A8F0);
  if (code >= 51) return const Color(0xFF4A7BD0);
  return const Color(0xFF8E8E93);
}

String wxText(int code) {
  const m = {
    0: 'Sonnig',
    1: 'Überwiegend sonnig',
    2: 'Teils bewölkt',
    3: 'Bedeckt',
    45: 'Nebel',
    48: 'Nebel mit Reif',
    51: 'Leichter Niesel',
    53: 'Niesel',
    55: 'Starker Niesel',
    56: 'Gefrierender Niesel',
    57: 'Gefrierender Niesel',
    61: 'Leichter Regen',
    63: 'Regen',
    65: 'Starker Regen',
    66: 'Gefrierender Regen',
    67: 'Gefrierender Regen',
    71: 'Leichter Schneefall',
    73: 'Schneefall',
    75: 'Starker Schneefall',
    77: 'Schneegriesel',
    80: 'Regenschauer',
    81: 'Regenschauer',
    82: 'Starke Schauer',
    85: 'Schneeschauer',
    86: 'Starke Schneeschauer',
    95: 'Gewitter',
    96: 'Gewitter mit Hagel',
    99: 'Gewitter mit Hagel',
  };
  return m[code] ?? 'Wetter';
}
