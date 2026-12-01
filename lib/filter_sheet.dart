import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'data.dart';
import 'models.dart';
import 'widgets.dart';

// ------------------------------------------------------------------ Zeitraum

Future<void> showDateSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    useSafeArea: true,
    backgroundColor: Hig.groupedBg(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (context) => const _DateSheet(),
  );
}

class _DateSheet extends StatelessWidget {
  const _DateSheet();

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    final now = dayOnly(DateTime.now());
    final we = AppState.weekendDays(now);
    Widget opt(String title, String sub, DateMode m, IconData icon) {
      final sel = app.dateMode == m;
      return LinkRowSelectable(
        icon: icon,
        title: title,
        subtitle: sub,
        selected: sel,
        onTap: () {
          app.setDateMode(m);
          Navigator.pop(context);
        },
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewPadding.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHandle(),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
          child: Text('Wann willst du fahren?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        ),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(children: [
            opt('Nächstes Wochenende', we.length == 1 ? fmtDay(we.first) : '${fmtDay(we.first)} – ${fmtDay(we.last)}',
                DateMode.weekend, Icons.weekend_rounded),
            opt('Heute', fmtDay(now), DateMode.today, Icons.today_rounded),
            opt('Morgen', fmtDay(now.add(const Duration(days: 1))), DateMode.tomorrow, Icons.event_rounded),
            LinkRowSelectable(
              icon: Icons.date_range_rounded,
              title: 'Eigener Zeitraum',
              subtitle: app.dateMode == DateMode.custom ? app.dateLabel : 'bis zu 9 Tage im Voraus',
              selected: app.dateMode == DateMode.custom,
              last: true,
              onTap: () async {
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 9)),
                  initialDateRange: DateTimeRange(start: we.first, end: we.last),
                  locale: const Locale('de'),
                  helpText: 'Zeitraum wählen',
                );
                if (r != null) {
                  app.setDateMode(DateMode.custom, from: r.start, to: r.end);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text('Die Wettervorhersage reicht etwa 9 Tage – je näher, desto genauer.',
              style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
        ),
      ]),
    );
  }
}

class LinkRowSelectable extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool last;
  final VoidCallback onTap;
  const LinkRowSelectable(
      {super.key, required this.icon, required this.title, required this.subtitle, required this.selected, required this.onTap, this.last = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: Hig.separator(context), width: 0.5)),
        ),
        child: Row(children: [
          Icon(icon, color: Hig.blue, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
              Text(subtitle, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
            ]),
          ),
          if (selected) const Icon(Icons.check_rounded, color: Hig.blue),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Startpunkt

Future<void> showOriginSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Hig.groupedBg(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (context) => const _OriginSheet(),
  );
}

class _OriginSheet extends StatefulWidget {
  const _OriginSheet();
  @override
  State<_OriginSheet> createState() => _OriginSheetState();
}

class _OriginSheetState extends State<_OriginSheet> {
  final _ctrl = TextEditingController();
  Timer? _deb;
  List<Place> _hits = [];
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _deb?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _deb?.cancel();
    if (q.trim().length < 3) {
      setState(() => _hits = []);
      return;
    }
    _deb = Timer(const Duration(milliseconds: 600), () => _search(q));
  }

  Future<void> _search(String q) async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await AppState.I.geocode(q.trim());
      if (!mounted) return;
      setState(() => _hits = r);
      if (r.isEmpty) setState(() => _err = 'Nichts gefunden');
    } catch (e) {
      if (mounted) setState(() => _err = 'Adresssuche fehlgeschlagen');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, mq.viewInsets.bottom + mq.viewPadding.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHandle(),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 6, 4, 12),
          child: Text('Startpunkt', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        ),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: LinkRowSelectable(
            icon: Icons.my_location_rounded,
            title: 'Mein Standort',
            subtitle: 'per GPS',
            selected: app.originIsGps && app.origin != null,
            last: true,
            onTap: () async {
              final err = await app.locate();
              if (!context.mounted) return;
              if (err != null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              } else {
                app.refreshWeather();
                Navigator.pop(context);
              }
            },
          ),
        ),
        const SizedBox(height: 14),
        CupertinoSearchTextField(
          controller: _ctrl,
          placeholder: 'Adresse oder Ort, z. B. Biberach',
          onChanged: _changed,
          onSubmitted: _search,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        if (!app.originIsGps && app.origin != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text('Aktuell: ${app.originLabel}', style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
          ),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (_err != null && !_busy)
          Padding(padding: const EdgeInsets.all(14), child: Text(_err!, style: TextStyle(color: Hig.secondary(context)))),
        if (_hits.isNotEmpty && !_busy)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(children: [
                for (var i = 0; i < _hits.length; i++)
                  LinkRow(
                    icon: Icons.place_rounded,
                    title: _hits[i].label,
                    subtitle: _hits[i].detail,
                    last: i == _hits.length - 1,
                    onTap: () {
                      app.setAddress(_hits[i]);
                      Navigator.pop(context);
                    },
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Filter

Future<void> showFilterSheet(BuildContext context) async {
  final app = AppState.I;
  final f = Filters.fromJson(app.filters.toJson());
  final before = app.filters.toJson().toString();
  await showModalBottomSheet(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Hig.groupedBg(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, sc) => _FilterBody(f: f, scroll: sc),
    ),
  );
  if (f.toJson().toString() != before) {
    app.updateFilters((x) {
      x
        ..maxDistKm = f.maxDistKm
        ..minKm = f.minKm
        ..minTop = f.minTop
        ..onlyGlacier = f.onlyGlacier
        ..maxPrice = f.maxPrice
        ..minScore = f.minScore
        ..onlyOpen = f.onlyOpen
        ..showAT = f.showAT
        ..showDE = f.showDE
        ..onlyFav = f.onlyFav
        ..considerTravel = f.considerTravel
        ..sort = f.sort;
    });
  }
}

class _FilterBody extends StatefulWidget {
  final Filters f;
  final ScrollController scroll;
  const _FilterBody({required this.f, required this.scroll});
  @override
  State<_FilterBody> createState() => _FilterBodyState();
}

class _FilterBodyState extends State<_FilterBody> {
  Filters get f => widget.f;

  Widget _slider({
    required String title,
    required String value,
    required double v,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500))),
          Text(value, style: TextStyle(fontSize: 15, color: Hig.secondary(context), fontWeight: FontWeight.w600)),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 4),
          child: Slider(value: v.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
        ),
      ]),
    );
  }

  Widget _switch(String title, String? sub, bool v, ValueChanged<bool> onChanged, {bool last = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: Hig.separator(context), width: 0.5)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
            if (sub != null) Text(sub, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
          ]),
        ),
        Switch(
          value: v,
          activeTrackColor: Hig.green,
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          onChanged: (x) => setState(() => onChanged(x)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    final mq = MediaQuery.of(context);
    return ListView(
      controller: widget.scroll,
      padding: EdgeInsets.fromLTRB(16, 0, 16, mq.viewPadding.bottom + 24),
      children: [
        const SheetHandle(),
        Row(children: [
          const Expanded(
            child: Text('Filter', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          ),
          TextButton(
            onPressed: () => setState(() {
              final d = Filters();
              f
                ..maxDistKm = d.maxDistKm
                ..minKm = d.minKm
                ..minTop = d.minTop
                ..onlyGlacier = d.onlyGlacier
                ..maxPrice = d.maxPrice
                ..minScore = d.minScore
                ..onlyOpen = d.onlyOpen
                ..showAT = d.showAT
                ..showDE = d.showDE
                ..onlyFav = d.onlyFav
                ..considerTravel = d.considerTravel
                ..sort = d.sort;
            }),
            child: const Text('Zurücksetzen'),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fertig')),
        ]),

        // ---------------------------------------------------- Sortierung
        Section(
          title: 'Sortieren nach',
          padding: const EdgeInsets.only(top: 14),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in SortMode.values)
              ChoiceChip(
                label: Text(sortLabels[m]!),
                selected: f.sort == m,
                showCheckmark: false,
                onSelected: (_) => setState(() => f.sort = m),
              ),
          ]),
        ),

        // ---------------------------------------------------- Bewertung
        Section(
          title: 'Bewertung',
          child: CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _slider(
                title: 'Mind. Wertung',
                value: f.minScore == 0 ? 'egal' : '${f.minScore}',
                v: f.minScore.toDouble(),
                min: 0,
                max: 90,
                divisions: 18,
                onChanged: (x) => setState(() => f.minScore = x.round()),
              ),
              Text('Bezieht sich auf den gewählten Zeitraum. Gebiete ohne Wetterdaten werden dann ausgeblendet.',
                  style: TextStyle(fontSize: 12, color: Hig.secondary(context))),
            ]),
          ),
        ),

        // ---------------------------------------------------- Anfahrt
        Section(
          title: 'Anfahrt',
          child: CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.trip_origin_rounded, color: Hig.blue, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(app.origin == null ? 'Kein Startpunkt gewählt' : 'Start: ${app.originLabel}',
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
                ),
                TextButton(onPressed: () => showOriginSheet(context).then((_) => setState(() {})), child: const Text('Ändern')),
              ]),
              _slider(
                title: 'Max. Entfernung (Luftlinie)',
                value: f.maxDistKm == 0 ? 'egal' : '${f.maxDistKm} km',
                v: f.maxDistKm == 0 ? 650 : f.maxDistKm.toDouble(),
                min: 50,
                max: 650,
                divisions: 24,
                onChanged: (x) => setState(() => f.maxDistKm = x >= 650 ? 0 : x.round()),
              ),
              const SizedBox(height: 4),
              _switch('Fahrzeit in Bewertung einbeziehen', 'Nähere Gebiete rutschen in „Beste Wahl“ nach oben',
                  f.considerTravel, (x) => f.considerTravel = x,
                  last: true),
            ]),
          ),
        ),

        // ---------------------------------------------------- Gebiet
        Section(
          title: 'Skigebiet',
          child: CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _slider(
                title: 'Mind. Pistenkilometer',
                value: f.minKm == 0 ? 'egal' : '${f.minKm} km',
                v: f.minKm.toDouble(),
                min: 0,
                max: 200,
                divisions: 40,
                onChanged: (x) => setState(() => f.minKm = x.round()),
              ),
              _slider(
                title: 'Mind. Höhe (Bergstation)',
                value: f.minTop == 0 ? 'egal' : '${f.minTop} m',
                v: f.minTop.toDouble(),
                min: 0,
                max: 3200,
                divisions: 32,
                onChanged: (x) => setState(() => f.minTop = x.round()),
              ),
              _slider(
                title: 'Max. Preis Tageskarte',
                value: f.maxPrice == 0 ? 'egal' : '${f.maxPrice} €',
                v: f.maxPrice == 0 ? 95 : f.maxPrice.toDouble(),
                min: 40,
                max: 95,
                divisions: 11,
                onChanged: (x) => setState(() => f.maxPrice = x >= 95 ? 0 : x.round()),
              ),
              if (f.maxPrice > 0)
                Text('Gebiete ohne hinterlegten Preis werden dann ausgeblendet.',
                    style: TextStyle(fontSize: 12, color: Hig.secondary(context))),
              const SizedBox(height: 6),
              _switch('Nur Gletscher', 'schneesicher, oft schon ab Oktober', f.onlyGlacier, (x) => f.onlyGlacier = x),
              _switch('Nur wahrscheinlich geöffnet', 'Saison + Schneelage laut Modell', f.onlyOpen, (x) => f.onlyOpen = x),
              _switch('Nur Favoriten', null, f.onlyFav, (x) => f.onlyFav = x, last: true),
            ]),
          ),
        ),

        // ---------------------------------------------------- Länder
        Section(
          title: 'Länder',
          child: Row(children: [
            FilterChip(
              label: const Text('🇦🇹 Österreich'),
              selected: f.showAT,
              onSelected: (x) => setState(() {
                f.showAT = x;
                if (!x && !f.showDE) f.showDE = true;
              }),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('🇩🇪 Deutschland'),
              selected: f.showDE,
              onSelected: (x) => setState(() {
                f.showDE = x;
                if (!x && !f.showAT) f.showAT = true;
              }),
            ),
          ]),
        ),
      ],
    );
  }
}
