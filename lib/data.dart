import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'scoring.dart';

const _ua = 'Ski-Planer/1.0 (Android; github.com/Tang0Lima)';

enum DateMode { weekend, today, tomorrow, custom }

enum SortMode { best, distance, size, price, fresh }

const sortLabels = {
  SortMode.best: 'Beste Wahl',
  SortMode.distance: 'Entfernung',
  SortMode.size: 'Pistenkilometer',
  SortMode.price: 'Preis',
  SortMode.fresh: 'Neuschnee',
};

class Place {
  final String label;
  final String detail;
  final LatLng pos;
  const Place(this.label, this.detail, this.pos);
}

/// Ein Gebiet mit allen berechneten Werten für den gewählten Zeitraum.
class Ranked {
  final SkiArea area;
  final double? airKm;
  final int? travelMin;
  final double? travelKm;
  final AreaWx? wx;
  final Score? score;
  final OpenInfo open;
  final double rank;
  const Ranked({
    required this.area,
    required this.airKm,
    required this.travelMin,
    required this.travelKm,
    required this.wx,
    required this.score,
    required this.open,
    required this.rank,
  });
}

class Filters {
  int maxDistKm; // 0 = egal
  int minKm;
  int minTop; // Gipfelhöhe in m
  bool onlyGlacier;
  int maxPrice; // 0 = egal
  int minScore; // 0 = egal
  bool onlyOpen;
  bool showAT;
  bool showDE;
  bool onlyFav;
  bool considerTravel;
  SortMode sort;

  Filters({
    this.maxDistKm = 300,
    this.minKm = 0,
    this.minTop = 0,
    this.onlyGlacier = false,
    this.maxPrice = 0,
    this.minScore = 0,
    this.onlyOpen = false,
    this.showAT = true,
    this.showDE = true,
    this.onlyFav = false,
    this.considerTravel = true,
    this.sort = SortMode.best,
  });

  int activeCount(bool hasOrigin) {
    var n = 0;
    if (hasOrigin && maxDistKm > 0) n++;
    if (minKm > 0) n++;
    if (minTop > 0) n++;
    if (onlyGlacier) n++;
    if (maxPrice > 0) n++;
    if (minScore > 0) n++;
    if (onlyOpen) n++;
    if (!showAT || !showDE) n++;
    if (onlyFav) n++;
    return n;
  }

  Map<String, dynamic> toJson() => {
        'maxDistKm': maxDistKm,
        'minKm': minKm,
        'minTop': minTop,
        'onlyGlacier': onlyGlacier,
        'maxPrice': maxPrice,
        'minScore': minScore,
        'onlyOpen': onlyOpen,
        'showAT': showAT,
        'showDE': showDE,
        'onlyFav': onlyFav,
        'considerTravel': considerTravel,
        'sort': sort.index,
      };

  factory Filters.fromJson(Map<String, dynamic> j) => Filters(
        maxDistKm: (j['maxDistKm'] as num?)?.toInt() ?? 300,
        minKm: (j['minKm'] as num?)?.toInt() ?? 0,
        minTop: (j['minTop'] as num?)?.toInt() ?? 0,
        onlyGlacier: j['onlyGlacier'] == true,
        maxPrice: (j['maxPrice'] as num?)?.toInt() ?? 0,
        minScore: (j['minScore'] as num?)?.toInt() ?? 0,
        onlyOpen: j['onlyOpen'] == true,
        showAT: j['showAT'] != false,
        showDE: j['showDE'] != false,
        onlyFav: j['onlyFav'] == true,
        considerTravel: j['considerTravel'] != false,
        sort: SortMode.values[((j['sort'] as num?)?.toInt() ?? 0).clamp(0, SortMode.values.length - 1)],
      );
}

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  late SharedPreferences _prefs;

  List<SkiArea> areas = [];
  final Map<String, SkiArea> byId = {};
  String? loadError;

  Filters filters = Filters();
  DateMode dateMode = DateMode.weekend;
  DateTime? customFrom, customTo;

  LatLng? origin;
  String originLabel = '';
  bool originIsGps = true;
  bool locating = false;

  bool showPistes = true;
  bool topoMap = false;
  bool showNames = true;
  double listExtent = 0.34;
  double detailExtent = 0.55;
  Set<String> favs = {};

  final Map<String, AreaWx> _wx = {};
  bool loadingWx = false;
  int wxPending = 0;
  String? wxError;

  // Fahrzeiten je Startpunkt
  String _travelKey = '';
  final Map<String, int> _travelMin = {};
  final Map<String, double> _travelKm = {};
  final Set<String> _travelAsked = {};
  bool loadingTravel = false;

  // ------------------------------------------------------------ Start

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final f = _prefs.getString('filters');
      if (f != null) filters = Filters.fromJson(jsonDecode(f) as Map<String, dynamic>);
    } catch (_) {}
    dateMode = DateMode.values[(_prefs.getInt('dateMode') ?? 0).clamp(0, DateMode.values.length - 1)];
    if (dateMode == DateMode.custom) dateMode = DateMode.weekend; // eigener Zeitraum veraltet schnell
    showPistes = _prefs.getBool('showPistes') ?? true;
    topoMap = _prefs.getBool('topoMap') ?? false;
    showNames = _prefs.getBool('showNames') ?? true;
    listExtent = _prefs.getDouble('listExtent') ?? 0.34;
    detailExtent = _prefs.getDouble('detailExtent') ?? 0.55;
    favs = (_prefs.getStringList('favs') ?? const []).toSet();
    originIsGps = _prefs.getBool('originIsGps') ?? true;
    final lat = _prefs.getDouble('originLat'), lon = _prefs.getDouble('originLon');
    if (lat != null && lon != null) {
      origin = LatLng(lat, lon);
      originLabel = _prefs.getString('originLabel') ?? '';
    }
    await _loadAreas();
  }

  Future<void> _loadAreas() async {
    try {
      final data = await rootBundle.load('assets/areas.json.gz');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final j = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;
      areas = [
        for (final a in (j['areas'] as List)) SkiArea.fromJson(a as Map<String, dynamic>),
      ];
      byId
        ..clear()
        ..addEntries(areas.map((a) => MapEntry(a.id, a)));
    } catch (e) {
      loadError = 'Skigebiete konnten nicht geladen werden: $e';
    }
  }

  /// Nach dem ersten Frame: Standort holen (falls gewünscht) und Wetter laden.
  Future<void> start() async {
    if (originIsGps) {
      await locate(silent: true);
    }
    await refreshWeather();
  }

  void _savePrefs() {
    _prefs.setString('filters', jsonEncode(filters.toJson()));
    _prefs.setInt('dateMode', dateMode.index);
    _prefs.setBool('showPistes', showPistes);
    _prefs.setBool('topoMap', topoMap);
    _prefs.setBool('showNames', showNames);
    _prefs.setStringList('favs', favs.toList());
    _prefs.setBool('originIsGps', originIsGps);
    if (origin != null) {
      _prefs.setDouble('originLat', origin!.latitude);
      _prefs.setDouble('originLon', origin!.longitude);
      _prefs.setString('originLabel', originLabel);
    }
  }

  void saveListExtent(double v) {
    listExtent = v;
    _prefs.setDouble('listExtent', v);
  }

  void saveDetailExtent(double v) {
    detailExtent = v;
    _prefs.setDouble('detailExtent', v);
  }

  // ------------------------------------------------------------ Einstellungen

  void updateFilters(void Function(Filters f) change, {bool reload = true}) {
    change(filters);
    _savePrefs();
    notifyListeners();
    if (reload) refreshWeather();
  }

  void setPistes(bool v) {
    showPistes = v;
    _savePrefs();
    notifyListeners();
  }

  void setTopo(bool v) {
    topoMap = v;
    _savePrefs();
    notifyListeners();
  }

  void setNames(bool v) {
    showNames = v;
    _savePrefs();
    notifyListeners();
  }

  bool isFav(String id) => favs.contains(id);

  void toggleFav(String id) {
    if (!favs.remove(id)) favs.add(id);
    _savePrefs();
    notifyListeners();
  }

  void setDateMode(DateMode m, {DateTime? from, DateTime? to}) {
    dateMode = m;
    if (m == DateMode.custom) {
      customFrom = from;
      customTo = to ?? from;
    }
    _savePrefs();
    notifyListeners();
  }

  // ------------------------------------------------------------ Zeitraum

  List<DateTime> get targetDays {
    final now = dayOnly(DateTime.now());
    switch (dateMode) {
      case DateMode.today:
        return [now];
      case DateMode.tomorrow:
        return [now.add(const Duration(days: 1))];
      case DateMode.custom:
        final f = customFrom ?? now;
        final t = customTo ?? f;
        final out = <DateTime>[];
        for (var d = dayOnly(f); !d.isAfter(dayOnly(t)) && out.length < 10; d = d.add(const Duration(days: 1))) {
          out.add(d);
        }
        return out.isEmpty ? [now] : out;
      case DateMode.weekend:
        return weekendDays(now);
    }
  }

  static List<DateTime> weekendDays(DateTime today) {
    final wd = today.weekday; // 1 = Mo … 7 = So
    if (wd == DateTime.sunday) return [today];
    final sat = today.add(Duration(days: DateTime.saturday - wd));
    return [sat, sat.add(const Duration(days: 1))];
  }

  String get dateLabel {
    final d = targetDays;
    final prefix = switch (dateMode) {
      DateMode.weekend => 'Wochenende',
      DateMode.today => 'Heute',
      DateMode.tomorrow => 'Morgen',
      DateMode.custom => '',
    };
    final range = d.length == 1 ? fmtDay(d.first) : '${fmtDay(d.first)} – ${fmtDay(d.last)}';
    return prefix.isEmpty ? range : '$prefix · $range';
  }

  // ------------------------------------------------------------ Startpunkt

  Future<String?> locate({bool silent = false}) async {
    locating = true;
    notifyListeners();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return 'Standort ist deaktiviert';
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return 'Keine Standortberechtigung';
      }
      Position? p;
      try {
        p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
        );
      } catch (_) {
        p = await Geolocator.getLastKnownPosition();
      }
      if (p == null) return 'Standort konnte nicht ermittelt werden';
      _setOrigin(LatLng(p.latitude, p.longitude), 'Mein Standort', gps: true);
      return null;
    } finally {
      locating = false;
      notifyListeners();
    }
  }

  void setAddress(Place p) {
    _setOrigin(p.pos, p.label, gps: false);
    refreshWeather();
  }

  void _setOrigin(LatLng p, String label, {required bool gps}) {
    origin = p;
    originLabel = label;
    originIsGps = gps;
    _savePrefs();
    notifyListeners();
  }

  Future<List<Place>> geocode(String q) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q,
      'format': 'jsonv2',
      'limit': '6',
      'countrycodes': 'de,at,ch,it,li',
      'accept-language': 'de',
    });
    final r = await http.get(uri, headers: {'User-Agent': _ua}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('Adresssuche: HTTP ${r.statusCode}');
    final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
    return [
      for (final e in list)
        Place(
          (e['name'] as String?)?.isNotEmpty == true ? e['name'] as String : (e['display_name'] as String).split(',').first,
          (e['display_name'] ?? '').toString(),
          LatLng(double.parse(e['lat'].toString()), double.parse(e['lon'].toString())),
        ),
    ];
  }

  // ------------------------------------------------------------ Filter + Ranking

  bool _passesStatic(SkiArea a) {
    final f = filters;
    if (a.country == 'AT' && !f.showAT) return false;
    if (a.country == 'DE' && !f.showDE) return false;
    if (f.minKm > 0 && a.km < f.minKm) return false;
    if (f.minTop > 0 && (a.maxEle ?? 0) < f.minTop) return false;
    if (f.onlyGlacier && !a.glacier) return false;
    if (f.maxPrice > 0 && (a.price == null || a.price! > f.maxPrice)) return false;
    if (f.onlyFav && !favs.contains(a.id)) return false;
    if (origin != null && f.maxDistKm > 0 && distKm(origin!, a.pos) > f.maxDistKm) return false;
    return true;
  }

  AreaWx? wxOf(String id) => _wx[id];

  int? travelMinOf(String id) => _travelKey == _originKey ? _travelMin[id] : null;
  double? travelKmOf(String id) => _travelKey == _originKey ? _travelKm[id] : null;

  String get _originKey =>
      origin == null ? '' : '${origin!.latitude.toStringAsFixed(3)},${origin!.longitude.toStringAsFixed(3)}';

  Ranked rankOf(SkiArea a, [List<DateTime>? days]) {
    final d = days ?? targetDays;
    final wx = _wx[a.id];
    final sc = computeScore(a, wx, d);
    final air = origin == null ? null : distKm(origin!, a.pos);
    final tm = travelMinOf(a.id);
    return Ranked(
      area: a,
      airKm: air,
      travelMin: tm,
      travelKm: travelKmOf(a.id),
      wx: wx,
      score: sc,
      open: openInfo(a, wx, d),
      rank: sc == null ? -999 : rankValue(sc.total, tm, air, filters.considerTravel && origin != null),
    );
  }

  /// Alle Gebiete, die die Filter erfüllen – sortiert.
  List<Ranked> ranked() {
    final days = targetDays;
    final out = <Ranked>[];
    for (final a in areas) {
      if (!_passesStatic(a)) continue;
      final r = rankOf(a, days);
      if (filters.onlyOpen && r.open.state != OpenState.likely) continue;
      if (filters.minScore > 0 && (r.score == null || r.score!.total < filters.minScore)) continue;
      out.add(r);
    }
    int byDist(Ranked a, Ranked b) =>
        (a.travelMin?.toDouble() ?? (a.airKm ?? 0) * 1.25).compareTo(b.travelMin?.toDouble() ?? (b.airKm ?? 0) * 1.25);
    switch (filters.sort) {
      case SortMode.best:
        out.sort((a, b) {
          final c = b.rank.compareTo(a.rank);
          return c != 0 ? c : b.area.km.compareTo(a.area.km);
        });
      case SortMode.distance:
        out.sort(byDist);
      case SortMode.size:
        out.sort((a, b) => b.area.km.compareTo(a.area.km));
      case SortMode.price:
        out.sort((a, b) => (a.area.price ?? 999).compareTo(b.area.price ?? 999));
      case SortMode.fresh:
        out.sort((a, b) => (b.score?.freshCm ?? -1).compareTo(a.score?.freshCm ?? -1));
    }
    return out;
  }

  List<SkiArea> search(String q) {
    final t = q.trim();
    if (t.isEmpty) return const [];
    final hits = areas.where((a) => a.matches(t)).toList()..sort((a, b) => b.km.compareTo(a.km));
    return hits.take(8).toList();
  }

  // ------------------------------------------------------------ Wetter (Open-Meteo)

  /// Lädt das Wetter für die (nach Filter) relevanten Gebiete.
  Future<void> refreshWeather({bool force = false}) async {
    if (areas.isEmpty) return;
    var cands = areas.where(_passesStatic).toList();
    if (origin != null) {
      cands.sort((a, b) => distKm(origin!, a.pos).compareTo(distKm(origin!, b.pos)));
    } else {
      cands.sort((a, b) => b.km.compareTo(a.km));
    }
    // kleine Gebiete zuletzt, max. 160 Gebiete pro Durchgang
    cands = cands.take(220).toList();
    final big = cands.where((a) => a.km >= 5).toList();
    final small = cands.where((a) => a.km < 5).toList();
    cands = [...big, ...small].take(160).toList();
    final now = DateTime.now();
    final need = cands.where((a) {
      final w = _wx[a.id];
      return force || w == null || now.difference(w.fetched).inMinutes > 180;
    }).toList();
    if (need.isNotEmpty) await _fetchWx(need);
    unawaited(refreshTravel());
  }

  Future<void> ensureWx(SkiArea a) async {
    final w = _wx[a.id];
    if (w != null && DateTime.now().difference(w.fetched).inMinutes < 180) return;
    await _fetchWx([a]);
  }

  Future<void> _fetchWx(List<SkiArea> list) async {
    loadingWx = true;
    wxPending = list.length;
    wxError = null;
    notifyListeners();
    try {
      const chunk = 40;
      for (var i = 0; i < list.length; i += chunk) {
        final part = list.sublist(i, (i + chunk).clamp(0, list.length));
        try {
          await _fetchWxChunk(part);
        } catch (e) {
          wxError = 'Wetter teilweise nicht geladen: ${_short(e)}';
        }
        wxPending = (list.length - i - part.length).clamp(0, list.length);
        notifyListeners();
      }
    } finally {
      loadingWx = false;
      wxPending = 0;
      notifyListeners();
    }
  }

  Future<void> _fetchWxChunk(List<SkiArea> part) async {
    final lats = <String>[], lons = <String>[], eles = <String>[];
    for (final a in part) {
      for (final e in [a.topEle, a.baseEle]) {
        lats.add(a.pos.latitude.toStringAsFixed(4));
        lons.add(a.pos.longitude.toStringAsFixed(4));
        eles.add(e.toString());
      }
    }
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lats.join(','),
      'longitude': lons.join(','),
      'elevation': eles.join(','),
      'daily':
          'weather_code,temperature_2m_max,temperature_2m_min,snowfall_sum,precipitation_sum,sunshine_duration,wind_speed_10m_max,wind_gusts_10m_max',
      'current': 'snow_depth,temperature_2m',
      'past_days': '3',
      'forecast_days': '10',
      'timezone': 'Europe/Berlin',
    });
    final r = await http.get(uri, headers: {'User-Agent': _ua}).timeout(const Duration(seconds: 40));
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        final j = jsonDecode(r.body);
        if (j is Map && j['reason'] != null) msg = j['reason'].toString();
      } catch (_) {}
      throw Exception(msg);
    }
    final body = jsonDecode(utf8.decode(r.bodyBytes));
    final list = body is List ? body : [body];
    final now = DateTime.now();
    for (var i = 0; i < part.length; i++) {
      if (2 * i + 1 >= list.length) break;
      final top = _parseElev(list[2 * i] as Map<String, dynamic>, part[i].topEle);
      final base = _parseElev(list[2 * i + 1] as Map<String, dynamic>, part[i].baseEle);
      _wx[part[i].id] = AreaWx(top: top, base: base, fetched: now);
    }
  }

  ElevWx _parseElev(Map<String, dynamic> j, int ele) {
    final cur = j['current'] as Map<String, dynamic>? ?? const {};
    final d = j['daily'] as Map<String, dynamic>? ?? const {};
    List<dynamic> col(String k) => (d[k] as List?) ?? const [];
    double v(List<dynamic> c, int i) => (i < c.length ? (c[i] as num?)?.toDouble() : null) ?? 0;
    final time = col('time');
    final code = col('weather_code'),
        tmax = col('temperature_2m_max'),
        tmin = col('temperature_2m_min'),
        snow = col('snowfall_sum'),
        prec = col('precipitation_sum'),
        sun = col('sunshine_duration'),
        wind = col('wind_speed_10m_max'),
        gust = col('wind_gusts_10m_max');
    final days = <DayWx>[];
    for (var i = 0; i < time.length; i++) {
      final dt = DateTime.tryParse(time[i].toString());
      if (dt == null) continue;
      days.add(DayWx(
        date: dt,
        code: v(code, i).round(),
        tMax: v(tmax, i),
        tMin: v(tmin, i),
        snowCm: v(snow, i),
        precipMm: v(prec, i),
        sunH: v(sun, i) / 3600.0,
        windMax: v(wind, i),
        gustMax: v(gust, i),
      ));
    }
    final sd = (cur['snow_depth'] as num?)?.toDouble();
    return ElevWx(
      elevation: ele,
      snowDepthCm: sd == null ? null : sd * 100,
      tempNow: (cur['temperature_2m'] as num?)?.toDouble(),
      days: days,
    );
  }

  // ------------------------------------------------------------ Fahrzeit (OSRM)

  Future<void> refreshTravel() async {
    if (origin == null || loadingTravel) return;
    final key = _originKey;
    if (key != _travelKey) {
      _travelKey = key;
      _travelMin.clear();
      _travelKm.clear();
      _travelAsked.clear();
    }
    final top = ranked().take(30).map((r) => r.area).where((a) => !_travelAsked.contains(a.id)).toList();
    if (top.isEmpty) return;
    loadingTravel = true;
    try {
      for (var i = 0; i < top.length; i += 25) {
        final part = top.sublist(i, (i + 25).clamp(0, top.length));
        _travelAsked.addAll(part.map((a) => a.id));
        try {
          await _fetchTravel(part, key);
        } catch (_) {
          // Fahrzeit ist optional – Luftlinie bleibt sichtbar
        }
        notifyListeners();
      }
    } finally {
      loadingTravel = false;
    }
  }

  Future<void> ensureTravel(SkiArea a) async {
    if (origin == null || travelMinOf(a.id) != null) return;
    if (_travelKey != _originKey) {
      _travelKey = _originKey;
      _travelMin.clear();
      _travelKm.clear();
      _travelAsked.clear();
    }
    _travelAsked.add(a.id);
    try {
      await _fetchTravel([a], _travelKey);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _fetchTravel(List<SkiArea> part, String key) async {
    final o = origin!;
    final coords = [
      '${o.longitude.toStringAsFixed(5)},${o.latitude.toStringAsFixed(5)}',
      for (final a in part) '${a.pos.longitude.toStringAsFixed(5)},${a.pos.latitude.toStringAsFixed(5)}',
    ].join(';');
    final uri = Uri.parse(
        'https://router.project-osrm.org/table/v1/driving/$coords?sources=0&annotations=duration,distance');
    final r = await http.get(uri, headers: {'User-Agent': _ua}).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    if (key != _travelKey) return;
    final dur = (j['durations'] as List?)?.first as List?;
    final dist = (j['distances'] as List?)?.first as List?;
    if (dur == null) return;
    for (var i = 0; i < part.length; i++) {
      final s = (dur.length > i + 1 ? dur[i + 1] as num? : null)?.toDouble();
      if (s != null) _travelMin[part[i].id] = (s / 60).round();
      final m = (dist != null && dist.length > i + 1 ? dist[i + 1] as num? : null)?.toDouble();
      if (m != null) _travelKm[part[i].id] = m / 1000;
    }
  }

  static String _short(Object e) {
    final s = e.toString().replaceFirst('Exception: ', '');
    return s.length > 80 ? '${s.substring(0, 80)}…' : s;
  }
}
