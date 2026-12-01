import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'area_detail.dart';
import 'data.dart';
import 'filter_sheet.dart';
import 'models.dart';
import 'scoring.dart';
import 'widgets.dart';

const _sheetMin = 0.13;
const _sheetMax = 0.93;
const _appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final app = AppState.I;
  final _map = MapController();
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _listCtrl = DraggableScrollableController();
  final _detailCtrl = DraggableScrollableController();

  String? _selId;
  double _listExt = 0;
  double _detailExt = 0;
  double _zoom = 7;
  bool _userMoved = false;

  @override
  void initState() {
    super.initState();
    _listExt = app.listExtent;
    _detailExt = app.detailExtent;
    _focus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await app.start();
      if (!mounted) return;
      if (app.origin != null && !_userMoved && _selId == null) {
        _map.move(app.origin!, 7.6);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _listCtrl.dispose();
    _detailCtrl.dispose();
    super.dispose();
  }

  double get _sheetExt => _selId == null ? _listExt : _detailExt;

  // ------------------------------------------------------------ Auswahl

  void _select(SkiArea a, {bool center = true, double? zoom}) {
    _focus.unfocus();
    setState(() => _selId = a.id);
    app.ensureWx(a);
    app.ensureTravel(a);
    final size = MediaQuery.of(context).size;
    final top = MediaQuery.of(context).viewPadding.top + 120;
    final sheetTop = size.height * (1 - _detailExt);
    var doCenter = center;
    if (!center) {
      final p = _map.camera.latLngToScreenPoint(a.pos);
      doCenter = p.y > sheetTop - 30 || p.y < top;
    }
    if (doCenter) {
      final targetY = (top + sheetTop) / 2;
      _map.move(a.pos, zoom ?? _map.camera.zoom, offset: Offset(0, targetY - size.height / 2));
    }
  }

  void _close() => setState(() => _selId = null);

  void _showPistes(SkiArea a) {
    app.setPistes(true);
    if (_detailCtrl.isAttached) {
      _detailCtrl.animateTo(0.22, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
    final mq = MediaQuery.of(context);
    final b = LatLngBounds(LatLng(a.south, a.west), LatLng(a.north, a.east));
    _map.fitCamera(CameraFit.bounds(
      bounds: b,
      padding: EdgeInsets.fromLTRB(30, mq.viewPadding.top + 130, 30, mq.size.height * 0.22 + 30),
      maxZoom: 14,
    ));
  }

  Future<void> _goHome() async {
    if (app.originIsGps) {
      final err = await app.locate();
      if (err != null) {
        _snack(err);
        return;
      }
    }
    if (app.origin == null) {
      if (mounted) await showOriginSheet(context);
      return;
    }
    _map.move(app.origin!, math.max(_map.camera.zoom, 8));
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ------------------------------------------------------------ Build

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final mq = MediaQuery.of(context);
        final ranked = app.ranked();
        final sel = _selId == null ? null : app.byId[_selId];
        final selRanked = sel == null ? null : app.rankOf(sel);
        final sheetPx = mq.size.height * _sheetExt;
        final showSide = sheetPx < mq.size.height * 0.66;
        return PopScope(
          canPop: _selId == null && !_focus.hasFocus,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_focus.hasFocus) {
              _focus.unfocus();
            } else if (_selId != null) {
              _close();
            }
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(children: [
              _buildMap(context, ranked, selRanked),
              if (showSide)
                Positioned(
                  right: 12,
                  bottom: sheetPx + 12,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    GlassCircleButton(
                      icon: Icons.layers_rounded,
                      tooltip: 'Kartenebenen',
                      active: app.showPistes,
                      onTap: _openLayers,
                    ),
                    const SizedBox(height: 10),
                    GlassCircleButton(
                      icon: app.originIsGps ? Icons.near_me_rounded : Icons.home_rounded,
                      tooltip: 'Zum Startpunkt',
                      onTap: _goHome,
                      child: app.locating
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : null,
                    ),
                  ]),
                ),
              if (showSide)
                Positioned(
                  left: 12,
                  bottom: sheetPx + 12,
                  child: GestureDetector(
                    onTap: _openAbout,
                    child: Glass(
                      radius: BorderRadius.circular(8),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      child: Text('© OpenStreetMap ⓘ', style: TextStyle(fontSize: 10.5, color: Hig.secondary(context))),
                    ),
                  ),
                ),
              if (selRanked != null) _detailSheet(context, selRanked) else _listSheet(context, ranked),
              Positioned(left: 12, right: 12, top: mq.viewPadding.top + 8, child: _buildTop(context)),
            ]),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------ Karte

  Widget _buildMap(BuildContext context, List<Ranked> ranked, Ranked? sel) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final markers = <Marker>[];
    final best = app.filters.sort == SortMode.best;
    for (var i = ranked.length - 1; i >= 0; i--) {
      final r = ranked[i];
      if (r.area.id == _selId) continue;
      markers.add(_marker(r, i, best));
    }
    if (sel != null) markers.add(_marker(sel, 0, best, selected: true));
    final origin = app.origin;
    if (origin != null) {
      markers.add(Marker(
        point: origin,
        width: 24,
        height: 24,
        child: Container(
          decoration: BoxDecoration(
            color: Hig.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.5),
            boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)],
          ),
        ),
      ));
    }
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: app.origin ?? const LatLng(47.35, 11.3),
        initialZoom: app.origin != null ? 7.6 : 7,
        minZoom: 5,
        maxZoom: 17,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onTap: (_, __) => _focus.unfocus(),
        onPositionChanged: (camera, hasGesture) {
          if (hasGesture) _userMoved = true;
          final z = camera.zoom;
          final changed = _tier(z) != _tier(_zoom);
          _zoom = z;
          if (changed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() {});
            });
          }
        },
      ),
      children: [
        if (app.topoMap)
          TileLayer(
            urlTemplate: 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'de.tang0lima.ski_planer',
            maxNativeZoom: 17,
          )
        else
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'de.tang0lima.ski_planer',
            tileBuilder: dark ? darkModeTileBuilder : null,
          ),
        if (app.showPistes)
          TileLayer(
            urlTemplate: 'https://tile.waymarkedtrails.org/slopes/{z}/{x}/{y}.png',
            userAgentPackageName: 'de.tang0lima.ski_planer',
            minZoom: 9,
            maxNativeZoom: 17,
          ),
        MarkerLayer(markers: markers),
      ],
    );
  }

  int _tier(double z) {
    if (z >= 10) return 4;
    if (z >= 8.6) return 3;
    if (z >= 7.4) return 2;
    if (z >= 6.4) return 1;
    return 0;
  }

  Marker _marker(Ranked r, int idx, bool best, {bool selected = false}) {
    final a = r.area;
    final t = _tier(_zoom);
    final label = selected ||
        app.showNames && t >= 4 ||
        app.showNames && t >= 3 && a.km >= 15 ||
        app.showNames && t >= 2 && (a.km >= 70 || (best && idx < 10)) ||
        app.showNames && t >= 1 && best && idx < 5;
    return Marker(
      point: a.pos,
      width: 160,
      height: 70,
      child: _AreaMarker(r: r, selected: selected, label: label, onTap: () => _select(a, center: false)),
    );
  }

  // ------------------------------------------------------------ Oben: Suche + Chips

  Widget _buildTop(BuildContext context) {
    final q = _search.text;
    final hits = (_focus.hasFocus && q.trim().isNotEmpty) ? app.search(q) : const <SkiArea>[];
    final nFilter = app.filters.activeCount(app.origin != null);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Glass(
            radius: BorderRadius.circular(14),
            child: SizedBox(
              height: 46,
              child: TextField(
                controller: _search,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (hits.isNotEmpty) _pick(hits.first);
                },
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Skigebiet suchen',
                  prefixIcon: Icon(Icons.search_rounded, color: Hig.secondary(context)),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          icon: Icon(Icons.cancel_rounded, color: Hig.secondary(context), size: 20),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Stack(clipBehavior: Clip.none, children: [
          GlassCircleButton(
            icon: Icons.tune_rounded,
            tooltip: 'Filter',
            active: nFilter > 0,
            onTap: () {
              _focus.unfocus();
              showFilterSheet(context);
            },
          ),
          if (nFilter > 0)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(color: Hig.blue, shape: BoxShape.circle),
                child: Text('$nFilter', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ),
        ]),
      ]),
      if (hits.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Glass(
            radius: BorderRadius.circular(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final a in hits)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.downhill_skiing_rounded, color: Hig.blue),
                  title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: Text('${fmtKm(a.km)} · ${a.subtitle}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => _pick(a),
                ),
            ]),
          ),
        ),
      if (hits.isEmpty && _focus.hasFocus && q.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Glass(
            radius: BorderRadius.circular(14),
            padding: const EdgeInsets.all(14),
            child: const Text('Kein Skigebiet gefunden'),
          ),
        ),
      if (!_focus.hasFocus)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _chip(Icons.calendar_today_rounded, app.dateLabel, () => showDateSheet(context)),
              const SizedBox(width: 8),
              _chip(
                app.origin == null ? Icons.add_location_alt_rounded : (app.originIsGps ? Icons.near_me_rounded : Icons.home_rounded),
                app.origin == null ? 'Startpunkt wählen' : (app.originIsGps ? 'Mein Standort' : app.originLabel),
                () => showOriginSheet(context),
              ),
            ]),
          ),
        ),
    ]);
  }

  Widget _chip(IconData icon, String text, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Glass(
        radius: BorderRadius.circular(20),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: Hig.blue),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(text,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 2),
          Icon(Icons.expand_more_rounded, size: 16, color: Hig.secondary(context)),
        ]),
      ),
    );
  }

  void _pick(SkiArea a) {
    _search.clear();
    _focus.unfocus();
    _select(a, center: true, zoom: math.max(_map.camera.zoom, 10));
  }

  // ------------------------------------------------------------ Liste

  Widget _sheetFrame({
    required Key key,
    required DraggableScrollableController ctrl,
    required double initial,
    required void Function(double) onExtent,
    required Widget Function(ScrollController sc) builder,
  }) {
    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (n) {
        onExtent(n.extent);
        return false;
      },
      child: DraggableScrollableSheet(
        key: key,
        controller: ctrl,
        initialChildSize: initial.clamp(_sheetMin, _sheetMax),
        minChildSize: _sheetMin,
        maxChildSize: _sheetMax,
        builder: (context, sc) => Container(
          decoration: BoxDecoration(
            color: Hig.groupedBg(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: const [BoxShadow(blurRadius: 18, color: Color(0x33000000))],
          ),
          clipBehavior: Clip.antiAlias,
          child: builder(sc),
        ),
      ),
    );
  }

  Widget _listSheet(BuildContext context, List<Ranked> ranked) {
    final mq = MediaQuery.of(context);
    final best = app.filters.sort == SortMode.best;
    return _sheetFrame(
      key: const ValueKey('list'),
      ctrl: _listCtrl,
      initial: _listExt,
      onExtent: (e) {
        if ((e - _listExt).abs() > 0.004) {
          setState(() => _listExt = e);
          app.saveListExtent(e);
        }
      },
      builder: (sc) => ListView.builder(
        controller: sc,
        padding: EdgeInsets.fromLTRB(16, 0, 16, mq.viewPadding.bottom + 24),
        itemCount: ranked.isEmpty ? 2 : ranked.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return _listHeader(context, ranked, best);
          if (ranked.isEmpty) return _emptyState(context);
          final r = ranked[i - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AreaRow(r: r, pos: best ? i : null, onTap: () => _select(r.area)),
          );
        },
      ),
    );
  }

  Widget _listHeader(BuildContext context, List<Ranked> ranked, bool best) {
    final title = best ? 'Beste Skigebiete' : 'Skigebiete · ${sortLabels[app.filters.sort]}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetHandle(),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            Text('${ranked.length} Gebiete · ${app.dateLabel}',
                style: TextStyle(fontSize: 13.5, color: Hig.secondary(context))),
          ]),
        ),
        CircleIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Wetter neu laden',
          onTap: () => app.refreshWeather(force: true),
        ),
      ]),
      if (app.loadingWx)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text('Wetter & Schnee werden geladen … ${app.wxPending > 0 ? '(${app.wxPending})' : ''}',
                style: TextStyle(fontSize: 13, color: Hig.secondary(context))),
          ]),
        ),
      if (app.wxError != null && !app.loadingWx)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(app.wxError!, style: const TextStyle(fontSize: 12.5, color: Hig.red)),
        ),
      if (app.origin == null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: CardBox(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.add_location_alt_rounded, color: Hig.blue),
              const SizedBox(width: 10),
              const Expanded(child: Text('Startpunkt wählen, um Entfernung und Fahrzeit einzubeziehen.')),
              TextButton(onPressed: () => showOriginSheet(context), child: const Text('Wählen')),
            ]),
          ),
        ),
      const SizedBox(height: 12),
    ]);
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(children: [
        Icon(Icons.filter_alt_off_rounded, size: 40, color: Hig.secondary(context)),
        const SizedBox(height: 10),
        Text(app.loadError ?? 'Keine Skigebiete passen zu den Filtern.', textAlign: TextAlign.center),
        const SizedBox(height: 10),
        FilledButton.tonal(onPressed: () => showFilterSheet(context), child: const Text('Filter anpassen')),
      ]),
    );
  }

  // ------------------------------------------------------------ Detail

  Widget _detailSheet(BuildContext context, Ranked r) {
    final mq = MediaQuery.of(context);
    return _sheetFrame(
      key: const ValueKey('detail'),
      ctrl: _detailCtrl,
      initial: _detailExt,
      onExtent: (e) {
        if ((e - _detailExt).abs() > 0.004) {
          setState(() => _detailExt = e);
          app.saveDetailExtent(e);
        }
      },
      builder: (sc) => ListView(
        controller: sc,
        padding: EdgeInsets.fromLTRB(16, 0, 16, mq.viewPadding.bottom + 28),
        children: [
          const SheetHandle(),
          AreaDetail(
            key: ValueKey(r.area.id),
            r: r,
            onClose: _close,
            onShowPistes: () => _showPistes(r.area),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ Ebenen + Info

  void _openLayers() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: Hig.groupedBg(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewPadding.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text('Karte', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            Row(children: [
              Expanded(
                child: _MapTypeCard(
                  title: 'Standard',
                  icon: Icons.map_rounded,
                  selected: !app.topoMap,
                  onTap: () => app.setTopo(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MapTypeCard(
                  title: 'Topografisch',
                  icon: Icons.terrain_rounded,
                  selected: app.topoMap,
                  onTap: () => app.setTopo(true),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(children: [
                const Icon(Icons.downhill_skiing_rounded, color: Hig.blue),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Pisten & Lifte', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
                    Text('ab Zoomstufe 9 · Farbe = Schwierigkeit', style: TextStyle(fontSize: 12.5)),
                  ]),
                ),
                Switch(
                  value: app.showPistes,
                  activeTrackColor: Hig.green,
                  thumbColor: const WidgetStatePropertyAll(Colors.white),
                  trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                  onChanged: app.setPistes,
                ),
              ]),
            ),
            const SizedBox(height: 10),
            CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(children: [
                const Icon(Icons.label_rounded, color: Hig.blue),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Namen der Skigebiete', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
                ),
                Switch(
                  value: app.showNames,
                  activeTrackColor: Hig.green,
                  thumbColor: const WidgetStatePropertyAll(Colors.white),
                  trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                  onChanged: app.setNames,
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  void _openAbout() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Hig.groupedBg(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewPadding.bottom + 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
              child: Text('Ski-Planer $_appVersion',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text('${app.areas.length} Skigebiete in Deutschland und Österreich',
                  style: TextStyle(color: Hig.secondary(context))),
            ),
            Section(
              title: 'So wird bewertet',
              padding: EdgeInsets.zero,
              child: CardBox(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text(
                    'Score 0–100 für deinen Zeitraum: 30 % Schneelage (Berg und Tal), 15 % Neuschnee der 3 Tage davor, '
                    '30 % Wetter (Sonne, Niederschlag, Wind), 25 % Größe. Abzüge bei Wärme und außerhalb der Saison. '
                    'Bei „Beste Wahl“ kostet zusätzlich jede 20 min Anfahrt einen Punkt (abschaltbar).',
                    style: TextStyle(height: 1.35),
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final s in const [75.0, 60.0, 45.0, 30.0, 10.0])
                      Pill('${s.round()}+', color: scoreColor(s), filled: true),
                  ]),
                ]),
              ),
            ),
            Section(
              title: 'Datenquellen',
              child: CardBox(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Column(children: [
                  LinkRow(
                    icon: Icons.landscape_rounded,
                    title: 'Skigebiete: OpenSkiMap',
                    subtitle: '© OpenStreetMap-Mitwirkende (ODbL)',
                    onTap: () => openUrl(context, 'https://openskimap.org'),
                  ),
                  LinkRow(
                    icon: Icons.map_rounded,
                    title: 'Karte: OpenStreetMap / OpenTopoMap',
                    subtitle: 'Pisten-Overlay: waymarkedtrails.org',
                    onTap: () => openUrl(context, 'https://www.openstreetmap.org/copyright'),
                  ),
                  LinkRow(
                    icon: Icons.cloud_rounded,
                    title: 'Wetter & Schneemodell: Open-Meteo',
                    subtitle: 'CC BY 4.0',
                    onTap: () => openUrl(context, 'https://open-meteo.com'),
                  ),
                  LinkRow(
                    icon: Icons.directions_car_rounded,
                    title: 'Fahrzeit: OSRM',
                    subtitle: 'project-osrm.org',
                    onTap: () => openUrl(context, 'https://project-osrm.org'),
                  ),
                  LinkRow(
                    icon: Icons.videocam_rounded,
                    title: 'Webcams: foto-webcam.eu',
                    onTap: () => openUrl(context, 'https://www.foto-webcam.eu'),
                  ),
                  LinkRow(
                    icon: Icons.euro_rounded,
                    title: 'Preise Österreich: urlaubshamster.at',
                    subtitle: 'Skipass-Preise 2026/27',
                    last: true,
                    onTap: () => openUrl(context, 'https://www.urlaubshamster.at/skipass-preise-2026-27/'),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
              child: Text(
                'Schneehöhen sind Modellwerte, keine Messungen. Öffnungsstatus und Saison sind Schätzungen – '
                'vor der Fahrt den Live-Schneebericht prüfen.',
                style: TextStyle(fontSize: 12.5, color: Hig.secondary(context)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Widgets

class _AreaMarker extends StatelessWidget {
  final Ranked r;
  final bool selected;
  final bool label;
  final VoidCallback onTap;
  const _AreaMarker({required this.r, required this.selected, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final sc = r.score?.total;
    final color = r.open.state == OpenState.closed ? const Color(0xFF9A9AA0) : scoreColor(sc);
    final big = sc != null;
    final d = selected ? 36.0 : (big ? 27.0 : (r.area.km >= 20 ? 15.0 : 11.0));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(height: 35 - d / 2),
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: selected ? 3 : 2),
            boxShadow: const [BoxShadow(blurRadius: 4, offset: Offset(0, 1), color: Color(0x55000000))],
          ),
          child: big
              ? Text(sc.round().toString(),
                  style: TextStyle(
                      color: Colors.white, fontSize: selected ? 14 : 11.5, fontWeight: FontWeight.w800, height: 1))
              : null,
        ),
      ),
      if (label)
        GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: dark ? const Color(0xE61C1C1E) : const Color(0xF2FFFFFF),
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [BoxShadow(blurRadius: 3, color: Color(0x33000000))],
            ),
            child: Text(
              r.area.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
            ),
          ),
        ),
    ]);
  }
}

class _AreaRow extends StatelessWidget {
  final Ranked r;
  final int? pos;
  final VoidCallback onTap;
  const _AreaRow({required this.r, required this.pos, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final a = r.area;
    final sc = r.score;
    final dist = r.travelMin != null
        ? fmtDuration(r.travelMin!)
        : (r.airKm != null ? '${fmtNum(r.airKm!)} km' : null);
    return Material(
      color: Hig.card(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          child: Row(children: [
            ScoreBadge(
              score: sc?.total,
              color: r.open.state == OpenState.closed ? const Color(0xFF9A9AA0) : scoreColor(sc?.total),
              size: 46,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (pos != null && pos! <= 3 && sc != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Text(['🥇', '🥈', '🥉'][pos! - 1], style: const TextStyle(fontSize: 14)),
                    ),
                  Expanded(
                    child: Text(a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                  ),
                  if (a.glacier)
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(Icons.landscape_rounded, size: 16, color: Hig.teal),
                    ),
                ]),
                const SizedBox(height: 2),
                Text(
                  [
                    fmtKm(a.km),
                    if (a.maxEle != null) 'bis ${a.maxEle} m',
                    if (dist != null) dist,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: Hig.secondary(context)),
                ),
                const SizedBox(height: 5),
                Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _mini(context, Icons.circle, r.open.label, r.open.color(context), size: 9),
                  if (sc != null && sc.freshCm >= 1)
                    _mini(context, Icons.ac_unit_rounded, '${fmtNum(sc.freshCm)} cm neu', const Color(0xFF3D8BD9)),
                  if (sc != null) _mini(context, Icons.wb_sunny_rounded, '${fmtNum(sc.sunH, 1)} h', const Color(0xFFF2A900)),
                  if (r.wx?.top.snowDepthCm != null)
                    _mini(context, Icons.terrain_rounded, '${fmtNum(r.wx!.top.snowDepthCm!)} cm', Hig.secondary(context)),
                  if (a.price != null) _mini(context, Icons.euro_rounded, fmtNum(a.price!, a.price! % 1 == 0 ? 0 : 2), Hig.green),
                ]),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: Hig.secondary(context)),
          ]),
        ),
      ),
    );
  }

  Widget _mini(BuildContext context, IconData icon, String text, Color c, {double size = 13}) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: size, color: c),
      const SizedBox(width: 3),
      Text(text, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context), fontWeight: FontWeight.w500)),
    ]);
  }
}

class _MapTypeCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _MapTypeCard({required this.title, required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Hig.card(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? Hig.blue : Colors.transparent, width: 2),
          ),
          child: Column(children: [
            Icon(icon, color: selected ? Hig.blue : Hig.secondary(context), size: 28),
            const SizedBox(height: 6),
            Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: selected ? Hig.blue : null)),
          ]),
        ),
      ),
    );
  }
}
