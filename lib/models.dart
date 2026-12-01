import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Ein Skigebiet aus assets/areas.json.gz (OpenSkiMap + kuratierte Daten).
class SkiArea {
  final String id;
  final String name;
  final String country; // AT / DE
  final String region;
  final String locality;
  final LatLng pos;
  final double south, west, north, east;
  final double km; // Abfahrts-Pistenkilometer gesamt
  final double kmEasy, kmMedium, kmHard, kmFreeride;
  final int lifts;
  final int bigLifts; // Sessel- und Kabinenbahnen
  final int? minEle, maxEle;
  final String website;
  final String wikidata;
  final double? price; // Tageskarte Erwachsene in €
  final String priceNote;
  final String priceName;
  final bool glacier;
  final List<Webcam> cams;
  final String _norm;

  SkiArea({
    required this.id,
    required this.name,
    required this.country,
    required this.region,
    required this.locality,
    required this.pos,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.km,
    required this.kmEasy,
    required this.kmMedium,
    required this.kmHard,
    required this.kmFreeride,
    required this.lifts,
    required this.bigLifts,
    required this.minEle,
    required this.maxEle,
    required this.website,
    required this.wikidata,
    required this.price,
    required this.priceNote,
    required this.priceName,
    required this.glacier,
    required this.cams,
  }) : _norm = normalize('$name $locality $priceName');

  factory SkiArea.fromJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    final bb = (j['bb'] as List?)?.map((e) => (e as num).toDouble()).toList() ?? const [0.0, 0.0, 0.0, 0.0];
    final lat = d('lat'), lon = d('lon');
    return SkiArea(
      id: (j['id'] ?? '').toString(),
      name: (j['n'] ?? '').toString(),
      country: (j['c'] ?? '').toString(),
      region: (j['r'] ?? '').toString(),
      locality: (j['loc'] ?? '').toString(),
      pos: LatLng(lat, lon),
      south: bb.length == 4 ? bb[0] : lat,
      west: bb.length == 4 ? bb[1] : lon,
      north: bb.length == 4 ? bb[2] : lat,
      east: bb.length == 4 ? bb[3] : lon,
      km: d('km'),
      kmEasy: d('ke'),
      kmMedium: d('ki'),
      kmHard: d('ka'),
      kmFreeride: d('kf'),
      lifts: (j['li'] as num?)?.toInt() ?? 0,
      bigLifts: (j['lg'] as num?)?.toInt() ?? 0,
      minEle: (j['mn'] as num?)?.toInt(),
      maxEle: (j['mx'] as num?)?.toInt(),
      website: (j['web'] ?? '').toString(),
      wikidata: (j['wd'] ?? '').toString(),
      price: (j['p'] as num?)?.toDouble(),
      priceNote: (j['pn'] ?? '').toString(),
      priceName: (j['pv'] ?? '').toString(),
      glacier: j['gl'] == true,
      cams: [
        for (final c in (j['cams'] as List? ?? const []))
          Webcam(
            id: (c['id'] ?? '').toString(),
            title: (c['t'] ?? '').toString(),
            distKm: (c['d'] as num?)?.toDouble() ?? 0,
          ),
      ],
    );
  }

  /// Höhe für die Wetterabfrage „Berg“ (etwas unter dem Gipfel, dort wird gefahren).
  int get topEle {
    final mx = maxEle, mn = minEle;
    if (mx == null) return 1800;
    if (mn == null) return mx;
    return (mx - (mx - mn) * 0.15).round();
  }

  int get baseEle => minEle ?? math.max(600, topEle - 800);

  int? get vertical => (minEle != null && maxEle != null) ? maxEle! - minEle! : null;

  String get countryName => country == 'AT' ? 'Österreich' : (country == 'DE' ? 'Deutschland' : country);

  String get subtitle {
    final parts = <String>[];
    if (locality.isNotEmpty && locality != name) parts.add(locality);
    final r = regionDe(region);
    if (r.isNotEmpty) parts.add(r);
    parts.add(countryName);
    return parts.join(' · ');
  }

  bool matches(String q) => _norm.contains(normalize(q));
}

class Webcam {
  final String id;
  final String title;
  final double distKm;
  const Webcam({required this.id, required this.title, required this.distKm});

  String get thumbUrl => 'https://www.foto-webcam.eu/webcam/$id/current/400.jpg';
  String get imageUrl => 'https://www.foto-webcam.eu/webcam/$id/current/1200.jpg';
  String get pageUrl => 'https://www.foto-webcam.eu/webcam/$id/';
}

/// Tageswerte einer Höhenlage.
class DayWx {
  final DateTime date;
  final int code;
  final double tMax, tMin;
  final double snowCm; // Neuschnee
  final double precipMm;
  final double sunH;
  final double windMax, gustMax;

  const DayWx({
    required this.date,
    required this.code,
    required this.tMax,
    required this.tMin,
    required this.snowCm,
    required this.precipMm,
    required this.sunH,
    required this.windMax,
    required this.gustMax,
  });
}

class ElevWx {
  final int elevation;
  final double? snowDepthCm; // aktuell, Modellwert
  final double? tempNow;
  final List<DayWx> days;
  const ElevWx({required this.elevation, required this.snowDepthCm, required this.tempNow, required this.days});

  DayWx? day(DateTime d) {
    for (final x in days) {
      if (sameDay(x.date, d)) return x;
    }
    return null;
  }
}

class AreaWx {
  final ElevWx top;
  final ElevWx base;
  final DateTime fetched;
  const AreaWx({required this.top, required this.base, required this.fetched});
}

// ------------------------------------------------------------------ Helfer

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String normalize(String s) {
  var t = s.toLowerCase();
  const rep = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss', 'é': 'e', 'è': 'e', '-': ' ', '–': ' ', '/': ' ', '.': ' '};
  rep.forEach((k, v) => t = t.replaceAll(k, v));
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String regionDe(String r) {
  const m = {
    'Tyrol': 'Tirol',
    'Salzburg': 'Salzburg',
    'Vorarlberg': 'Vorarlberg',
    'Carinthia': 'Kärnten',
    'Styria': 'Steiermark',
    'Upper Austria': 'Oberösterreich',
    'Lower Austria': 'Niederösterreich',
    'Bavaria': 'Bayern',
    'Baden-Württemberg': 'Baden-Württemberg',
    'Baden-Wurttemberg': 'Baden-Württemberg',
    'Hesse': 'Hessen',
    'Saxony': 'Sachsen',
    'Thuringia': 'Thüringen',
    'North Rhine-Westphalia': 'Nordrhein-Westfalen',
    'Lower Saxony': 'Niedersachsen',
    'Rhineland-Palatinate': 'Rheinland-Pfalz',
    'Saxony-Anhalt': 'Sachsen-Anhalt',
    'Vienna': 'Wien',
  };
  if (r.startsWith('AT-') || r.startsWith('DE-')) return '';
  return m[r] ?? r;
}

double distKm(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b) / 1000.0;

String fmtNum(double v, [int digits = 0]) => v.toStringAsFixed(digits).replaceAll('.', ',');

String fmtKm(double v) => '${fmtNum(v, v < 10 ? 1 : 0)} km';

String fmtPrice(double p) {
  final s = p.toStringAsFixed(2).replaceAll('.', ',');
  return '$s €';
}

String fmtDuration(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  return '$h:${m.toString().padLeft(2, '0')} h';
}

const weekdaysShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const monthsShort = ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'];

String fmtDay(DateTime d) => '${weekdaysShort[d.weekday - 1]} ${d.day}.${d.month}.';
