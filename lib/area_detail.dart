import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'data.dart';
import 'models.dart';
import 'scoring.dart';
import 'widgets.dart';

/// Inhalt des Detailfensters eines Skigebiets.
class AreaDetail extends StatefulWidget {
  final Ranked r;
  final VoidCallback onClose;
  final VoidCallback onShowPistes;
  const AreaDetail({super.key, required this.r, required this.onClose, required this.onShowPistes});

  @override
  State<AreaDetail> createState() => _AreaDetailState();
}

class _AreaDetailState extends State<AreaDetail> {
  bool _top = true; // Wetter Berg / Tal

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    final r = widget.r;
    final a = r.area;
    final sc = r.score;
    final days = app.targetDays;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ---------------------------------------------------------- Kopf
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.15)),
            const SizedBox(height: 3),
            Text(a.subtitle, style: TextStyle(fontSize: 14.5, color: Hig.secondary(context))),
          ]),
        ),
        const SizedBox(width: 8),
        CircleIconButton(
          icon: app.isFav(a.id) ? Icons.star_rounded : Icons.star_outline_rounded,
          color: app.isFav(a.id) ? const Color(0xFFFFB800) : null,
          tooltip: app.isFav(a.id) ? 'Favorit entfernen' : 'Als Favorit merken',
          onTap: () => app.toggleFav(a.id),
        ),
        const SizedBox(width: 8),
        CircleIconButton(icon: Icons.close_rounded, tooltip: 'Schließen', onTap: widget.onClose),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        Pill(r.open.label, color: r.open.color(context), icon: Icons.circle),
        if (a.glacier) const Pill('Gletscher', color: Hig.teal, icon: Icons.landscape_rounded),
        if (r.travelMin != null)
          Pill(fmtDuration(r.travelMin!), color: Hig.indigo, icon: Icons.directions_car_rounded)
        else if (r.airKm != null)
          Pill('${fmtNum(r.airKm!)} km Luftlinie', color: Hig.indigo, icon: Icons.near_me_rounded),
        if (a.price != null) Pill(fmtPrice(a.price!), color: Hig.green, icon: Icons.confirmation_number_rounded),
      ]),
      const SizedBox(height: 14),
      // ---------------------------------------------------------- Aktionen
      Row(children: [
        Expanded(
          child: ActionTile(
            icon: Icons.directions_car_filled_rounded,
            label: 'Route',
            primary: true,
            onTap: () => openUrl(context,
                'https://www.google.com/maps/dir/?api=1&destination=${a.pos.latitude},${a.pos.longitude}&travelmode=driving'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ActionTile(icon: Icons.map_rounded, label: 'Pisten', onTap: widget.onShowPistes),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ActionTile(
            icon: Icons.sensors_rounded,
            label: 'Live',
            onTap: () => openUrl(context, luckyUrl('bergfex ${a.name} schneebericht')),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ActionTile(
            icon: Icons.public_rounded,
            label: 'Website',
            onTap: () => openUrl(context, a.website.isNotEmpty ? a.website : luckyUrl('${a.name} skigebiet')),
          ),
        ),
      ]),

      // ---------------------------------------------------------- Bewertung
      Section(
        title: 'Bewertung',
        trailing: Text(app.dateLabel, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
        child: CardBox(
          child: sc == null
              ? Row(children: [
                  if (app.loadingWx)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  Expanded(
                    child: Text(
                      app.loadingWx ? 'Wetter wird geladen …' : 'Für diesen Zeitraum gibt es noch keine Vorhersage.',
                      style: TextStyle(color: Hig.secondary(context)),
                    ),
                  ),
                ])
              : _ScoreView(sc: sc),
        ),
      ),

      // ---------------------------------------------------------- Schnee
      if (r.wx != null)
        Section(
          title: 'Schnee',
          trailing: Text('Modellwerte', style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
          child: TileGrid(children: [
            StatTile(
              label: 'Berg · ${r.wx!.top.elevation} m',
              value: _cm(r.wx!.top.snowDepthCm),
              sub: 'Schneehöhe aktuell',
              icon: Icons.terrain_rounded,
              color: Hig.blue,
            ),
            StatTile(
              label: 'Tal · ${r.wx!.base.elevation} m',
              value: _cm(r.wx!.base.snowDepthCm),
              sub: 'Schneehöhe aktuell',
              icon: Icons.home_work_rounded,
              color: Hig.blue,
            ),
            StatTile(
              label: 'Neuschnee 72 h',
              value: '${fmtNum(_snowSum(r.wx!.top, DateTime.now().subtract(const Duration(days: 3)), DateTime.now().subtract(const Duration(days: 1))))} cm',
              sub: 'die letzten 3 Tage (Berg)',
              icon: Icons.ac_unit_rounded,
              color: Hig.teal,
            ),
            StatTile(
              label: 'Schneefall erwartet',
              value: '${fmtNum(_snowSum(r.wx!.top, DateTime.now(), days.last))} cm',
              sub: 'bis ${fmtDay(days.last)} (Berg)',
              icon: Icons.cloudy_snowing,
              color: Hig.teal,
            ),
          ]),
        ),

      // ---------------------------------------------------------- Wetter
      if (r.wx != null)
        Section(
          title: 'Wetter',
          trailing: SizedBox(
            width: 150,
            child: CupertinoSlidingSegmentedControl<bool>(
              groupValue: _top,
              children: const {
                true: Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('Berg', style: TextStyle(fontSize: 13))),
                false: Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('Tal', style: TextStyle(fontSize: 13))),
              },
              onValueChanged: (v) => setState(() => _top = v ?? true),
            ),
          ),
          child: _WeatherStrip(elev: _top ? r.wx!.top : r.wx!.base, highlight: days),
        ),

      // ---------------------------------------------------------- Gebiet
      Section(
        title: 'Skigebiet',
        child: TileGrid(children: [
          StatTile(
            label: 'Pisten',
            value: fmtKm(a.km),
            sub: a.kmFreeride > 0 ? '+ ${fmtKm(a.kmFreeride)} Freeride/Skiroute' : 'Abfahrten (OpenStreetMap)',
            icon: Icons.downhill_skiing_rounded,
            color: Hig.blue,
            extra: _DifficultyBar(a: a),
          ),
          StatTile(
            label: 'Lifte',
            value: a.lifts > 0 ? '${a.lifts}' : '–',
            sub: a.bigLifts > 0 ? 'davon ${a.bigLifts} Sessel/Gondel' : null,
            icon: Icons.airline_seat_recline_normal_rounded,
            color: Hig.indigo,
          ),
          StatTile(
            label: 'Höhe',
            value: a.minEle != null && a.maxEle != null ? '${a.minEle} – ${a.maxEle} m' : (a.maxEle != null ? 'bis ${a.maxEle} m' : '–'),
            sub: a.vertical != null ? '${a.vertical} Hm Differenz' : null,
            icon: Icons.height_rounded,
            color: Hig.orange,
          ),
          StatTile(
            label: 'Tageskarte',
            value: a.price != null ? fmtPrice(a.price!) : '–',
            sub: a.price != null
                ? (a.priceNote.isNotEmpty ? a.priceNote : 'Erwachsene, Saison 26/27')
                : (a.priceNote.isNotEmpty ? a.priceNote : 'kein Preis hinterlegt'),
            icon: Icons.confirmation_number_rounded,
            color: Hig.green,
          ),
          StatTile(
            label: 'Saison (typisch)',
            value: typicalSeason(a).label,
            sub: 'ca. ${typicalSeason(a).days} Tage · geschätzt',
            icon: Icons.date_range_rounded,
            color: Hig.red,
          ),
          StatTile(
            label: 'Anfahrt',
            value: r.travelMin != null
                ? fmtDuration(r.travelMin!)
                : (r.airKm != null ? '${fmtNum(r.airKm!)} km' : '–'),
            sub: r.travelMin != null
                ? '${fmtNum(r.travelKm ?? 0)} km mit dem Auto'
                : (r.airKm != null ? 'Luftlinie ab ${app.originLabel}' : 'Startpunkt wählen'),
            icon: Icons.directions_car_rounded,
            color: Hig.indigo,
          ),
        ]),
      ),

      // ---------------------------------------------------------- Live
      Section(
        title: 'Offene Pisten & Lifte',
        child: CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Live-Daten (offene Pistenkilometer, Lifte in Betrieb, gemessene Schneehöhe) gibt es nicht als freie '
              'Datenquelle. Der Status oben ist eine Schätzung aus Saison und Schneemodell.',
              style: TextStyle(fontSize: 13.5, color: Hig.secondary(context), height: 1.35),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.sensors_rounded, size: 18),
                  label: const Text('Schneebericht'),
                  onPressed: () => openUrl(context, luckyUrl('bergfex ${a.name} schneebericht')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.cable_rounded, size: 18),
                  label: const Text('Liftstatus'),
                  onPressed: () => openUrl(context, luckyUrl('${a.name} lifte pisten geöffnet aktuell')),
                ),
              ),
            ]),
          ]),
        ),
      ),

      // ---------------------------------------------------------- Webcams
      Section(
        title: 'Webcams',
        trailing: TextButton(
          onPressed: () => openUrl(context, luckyUrl('bergfex ${a.name} webcams')),
          child: const Text('Alle'),
        ),
        child: a.cams.isEmpty
            ? CardBox(
                child: Text('Keine freie Webcam direkt im Gebiet – „Alle“ öffnet die Webcams bei bergfex.',
                    style: TextStyle(fontSize: 13.5, color: Hig.secondary(context))),
              )
            : SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: a.cams.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => _CamThumb(cam: a.cams[i]),
                ),
              ),
      ),

      // ---------------------------------------------------------- Links
      Section(
        title: 'Mehr',
        child: CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(children: [
            LinkRow(
              icon: Icons.map_outlined,
              title: 'Pistenplan',
              subtitle: 'offizieller Panoramaplan',
              onTap: () => openUrl(context, luckyUrl('skiresort.de ${a.name} pistenplan')),
            ),
            LinkRow(
              icon: Icons.layers_rounded,
              title: 'OpenSkiMap',
              subtitle: 'Pisten und Lifte interaktiv',
              onTap: () => openUrl(context, 'https://openskimap.org/#13/${a.pos.latitude}/${a.pos.longitude}'),
            ),
            LinkRow(
              icon: Icons.star_rate_rounded,
              title: 'Testbericht & Bewertung',
              subtitle: 'skiresort.de',
              onTap: () => openUrl(context, luckyUrl('skiresort.de ${a.name} testbericht')),
            ),
            LinkRow(
              icon: Icons.warning_amber_rounded,
              title: 'Lawinenlagebericht',
              subtitle: a.country == 'AT' ? 'avalanche.report' : 'lawinenwarndienst-bayern.de',
              last: true,
              onTap: () => openUrl(
                  context, a.country == 'AT' ? 'https://avalanche.report' : 'https://www.lawinenwarndienst-bayern.de'),
            ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 16, left: 4, right: 4),
        child: Text(
          'Daten: OpenSkiMap/© OpenStreetMap-Mitwirkende · Wetter: Open-Meteo · Webcams: foto-webcam.eu'
          '${a.price != null ? ' · Preis: ${a.country == 'AT' ? 'urlaubshamster.at' : 'Preisvergleich 26/27'}' : ''}'
          ' · Angaben ohne Gewähr',
          style: TextStyle(fontSize: 11.5, color: Hig.secondary(context)),
        ),
      ),
    ]);
  }

  static String _cm(double? v) => v == null ? '–' : '${fmtNum(v)} cm';

  static double _snowSum(ElevWx e, DateTime from, DateTime to) {
    final f = dayOnly(from), t = dayOnly(to);
    var s = 0.0;
    for (final d in e.days) {
      final x = dayOnly(d.date);
      if (!x.isBefore(f) && !x.isAfter(t)) s += d.snowCm;
    }
    return s;
  }
}

class _ScoreView extends StatelessWidget {
  final Score sc;
  const _ScoreView({required this.sc});

  @override
  Widget build(BuildContext context) {
    Widget bar(String label, double v, Color c) => Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Row(children: [
            SizedBox(width: 88, child: Text(label, style: const TextStyle(fontSize: 13.5))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: v.clamp(0.0, 1.0),
                  minHeight: 8,
                  color: c,
                  backgroundColor: Hig.fill(context),
                ),
              ),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        ScoreBadge(score: sc.total, color: scoreColor(sc.total), size: 54),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_verdict(sc.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              '☀ ${fmtNum(sc.sunH, 1)} h · ${fmtNum(sc.tMaxTop)} °C Berg · Wind ${fmtNum(sc.windTop)} km/h',
              style: TextStyle(fontSize: 13, color: Hig.secondary(context)),
            ),
          ]),
        ),
      ]),
      const SizedBox(height: 8),
      bar('Schneelage', sc.snow, Hig.blue),
      bar('Neuschnee', sc.fresh, Hig.teal),
      bar('Wetter', sc.weather, Hig.orange),
      bar('Größe', sc.size, Hig.indigo),
      if (sc.pros.isNotEmpty || sc.cons.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in sc.pros) Pill(p, color: Hig.green, icon: Icons.thumb_up_alt_rounded),
          for (final c in sc.cons) Pill(c, color: Hig.red, icon: Icons.thumb_down_alt_rounded),
        ]),
      ],
    ]);
  }

  static String _verdict(double s) {
    if (s >= 70) return 'Top-Bedingungen';
    if (s >= 55) return 'Gute Bedingungen';
    if (s >= 40) return 'Ganz ordentlich';
    if (s >= 25) return 'Eher mäßig';
    return 'Lieber woanders';
  }
}

class _DifficultyBar extends StatelessWidget {
  final SkiArea a;
  const _DifficultyBar({required this.a});

  @override
  Widget build(BuildContext context) {
    final tot = a.kmEasy + a.kmMedium + a.kmHard;
    if (tot <= 0) return const SizedBox();
    Widget seg(double v, Color c) => v <= 0 ? const SizedBox() : Expanded(flex: (v * 10).round().clamp(1, 100000), child: Container(height: 7, color: c));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Row(children: [
          seg(a.kmEasy, const Color(0xFF2F80ED)),
          seg(a.kmMedium, const Color(0xFFEB3B3B)),
          seg(a.kmHard, const Color(0xFF1C1C1E)),
        ]),
      ),
      const SizedBox(height: 5),
      Text(
        'blau ${fmtNum(a.kmEasy)} · rot ${fmtNum(a.kmMedium)} · schwarz ${fmtNum(a.kmHard)} km',
        style: TextStyle(fontSize: 11.5, color: Hig.secondary(context)),
      ),
    ]);
  }
}

class _WeatherStrip extends StatelessWidget {
  final ElevWx elev;
  final List<DateTime> highlight;
  const _WeatherStrip({required this.elev, required this.highlight});

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    final days = elev.days.where((d) => !dayOnly(d.date).isBefore(today)).toList();
    return SizedBox(
      height: 176,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final d = days[i];
          final hl = highlight.any((h) => sameDay(h, d.date));
          return Container(
            width: 74,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: hl ? Hig.blue.withAlpha(34) : Hig.card(context),
              borderRadius: BorderRadius.circular(14),
              border: hl ? Border.all(color: Hig.blue, width: 1.4) : null,
            ),
            child: Column(children: [
              Text(sameDay(d.date, today) ? 'Heute' : weekdaysShort[d.date.weekday - 1],
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: hl ? Hig.blue : null)),
              Text('${d.date.day}.${d.date.month}.', style: TextStyle(fontSize: 11, color: Hig.secondary(context))),
              const SizedBox(height: 6),
              Tooltip(message: wxText(d.code), child: Icon(wxIcon(d.code), color: wxColor(d.code), size: 26)),
              const SizedBox(height: 6),
              Text('${fmtNum(d.tMax)}°', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text('${fmtNum(d.tMin)}°', style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
              const Spacer(),
              if (d.snowCm >= 0.5)
                Text('❄ ${fmtNum(d.snowCm)} cm',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF3D8BD9)))
              else
                Text('☀ ${fmtNum(d.sunH)} h', style: TextStyle(fontSize: 11.5, color: Hig.secondary(context))),
              Text('💨 ${fmtNum(d.gustMax > 0 ? d.gustMax : d.windMax)}',
                  style: TextStyle(fontSize: 11, color: Hig.secondary(context))),
            ]),
          );
        },
      ),
    );
  }
}

class _CamThumb extends StatelessWidget {
  final Webcam cam;
  const _CamThumb({required this.cam});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebcamScreen(cam: cam))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 200,
          child: Stack(fit: StackFit.expand, children: [
            Image.network(
              cam.thumbUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: Hig.fill(context),
                alignment: Alignment.center,
                child: Icon(Icons.videocam_off_rounded, color: Hig.secondary(context)),
              ),
              loadingBuilder: (c, child, p) =>
                  p == null ? child : Container(color: Hig.fill(context), alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 2)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xAA000000)],
                  ),
                ),
                child: Text(cam.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class WebcamScreen extends StatelessWidget {
  final Webcam cam;
  const WebcamScreen({super.key, required this.cam});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(cam.title, style: const TextStyle(fontSize: 17)),
        actions: [
          IconButton(
            tooltip: 'Auf foto-webcam.eu öffnen',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => openUrl(context, cam.pageUrl),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            maxScale: 6,
            child: Image.network(
              cam.imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Text('Bild nicht verfügbar', style: TextStyle(color: Colors.white70)),
              loadingBuilder: (c, child, p) => p == null ? child : const CircularProgressIndicator(),
            ),
          ),
        ),
      ),
    );
  }
}
