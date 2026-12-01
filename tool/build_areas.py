#!/usr/bin/env python3
"""Baut assets/areas.json.gz aus OpenSkiMap-Daten (Skigebiete DE + AT).

- Skigebiete, Pisten-km nach Schwierigkeit, Lifte, Höhen: OpenSkiMap (© OpenStreetMap-Mitwirkende)
- Preise/Gletscher: tool/curated.json (Quellen siehe dort)
- Webcams: foto-webcam.eu (öffentliche Kameraliste), best effort

Aufruf:  python3 tool/build_areas.py [ski_areas.geojson] [webcams.json]
Ohne Argumente werden die Dateien heruntergeladen.
"""
import gzip
import json
import math
import os
import re
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'areas.json.gz')
REPORT = os.path.join(ROOT, 'tool', 'match_report.txt')
CURATED = os.path.join(ROOT, 'tool', 'curated.json')

AREA_URLS = [
    'https://tiles.openskimap.org/geojson/ski_areas.geojson',
    'https://tiles.skimap.org/geojson/ski_areas.geojson',
]
CAM_URLS = ['https://www.foto-webcam.eu/webcam/include/metadata.php']
COUNTRIES = {'AT', 'DE'}
# grober Rahmen DE + AT (für Einträge ohne Länderangabe)
BBOX = (45.8, 5.8, 55.1, 17.2)  # s, w, n, e
MIN_KM = 1.0
RAW = []  # (name, lat, lon, grund) für die Fehlersuche
UA = 'Ski-Planer-Datenbau/1.0 (github.com/Tang0Lima)'


def log(*a):
    print(*a, flush=True)


def fetch(url, timeout=300):
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def hav(lat1, lon1, lat2, lon2):
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def norm(s):
    s = (s or '').lower()
    for a, b in (('ä', 'ae'), ('ö', 'oe'), ('ü', 'ue'), ('ß', 'ss'), ('é', 'e'), ('è', 'e')):
        s = s.replace(a, b)
    s = re.sub(r'[^a-z0-9]+', ' ', s)
    return ' ' + re.sub(r'\s+', ' ', s).strip() + ' '


def coords_of(geom):
    """Alle Koordinaten (lon, lat) einer Geometrie."""
    if not geom:
        return []
    t = geom.get('type')
    c = geom.get('coordinates')
    if t == 'Point':
        return [c]
    if t in ('LineString', 'MultiPoint'):
        return c
    if t in ('Polygon', 'MultiLineString'):
        return [p for ring in c for p in ring]
    if t == 'MultiPolygon':
        return [p for poly in c for ring in poly for p in ring]
    if t == 'GeometryCollection':
        return [p for g in geom.get('geometries', []) for p in coords_of(g)]
    return []


def num(v):
    try:
        if v is None:
            return None
        f = float(v)
        return f if math.isfinite(f) else None
    except (TypeError, ValueError):
        return None


def get(d, *path):
    for k in path:
        if not isinstance(d, dict):
            return None
        d = d.get(k)
    return d


DIFF_MAP = {
    'novice': 'e', 'easy': 'e',
    'intermediate': 'i',
    'advanced': 'a', 'expert': 'a', 'extreme': 'a',
    'freeride': 'f',
}


def run_stats(props):
    st = props.get('statistics') or {}
    runs = st.get('runs') or {}
    by_act = runs.get('byActivity') or {}
    dh = by_act.get('downhill') or by_act.get('alpine') or {}
    by_diff = dh.get('byDifficulty') or {}
    km = {'e': 0.0, 'i': 0.0, 'a': 0.0, 'f': 0.0, 'o': 0.0}
    for diff, v in by_diff.items():
        l = num((v or {}).get('lengthInKm')) or 0.0
        km[DIFF_MAP.get(diff, 'o')] += l
    lifts = 0
    gondolas = 0
    lby = get(st, 'lifts', 'byType') or {}
    for typ, v in lby.items():
        c = int(num((v or {}).get('count')) or 0)
        lifts += c
        if typ in ('gondola', 'cable_car', 'mixed_lift', 'chair_lift'):
            gondolas += c
    mn = num(st.get('minElevation'))
    mx = num(st.get('maxElevation'))
    if mn is None:
        mn = num(runs.get('minElevation')) or num(get(st, 'lifts', 'minElevation'))
    if mx is None:
        mx = num(runs.get('maxElevation')) or num(get(st, 'lifts', 'maxElevation'))
    return km, lifts, gondolas, mn, mx


def country_of(props):
    loc = props.get('location')
    if not isinstance(loc, dict) or not loc:
        places = props.get('places') or props.get('locations') or []
        loc = places[0] if places and isinstance(places, list) and isinstance(places[0], dict) else {}
    c = loc.get('iso3166_1Alpha2')
    loc_en = get(loc, 'localized', 'en') or {}
    region = loc_en.get('region') or loc.get('iso3166_2')
    locality = loc_en.get('locality')
    return c, region, locality


def load_areas(path):
    raw = open(path, 'rb').read()
    if raw[:2] == b'\x1f\x8b':
        raw = gzip.decompress(raw)
    data = json.loads(raw)
    feats = data['features'] if isinstance(data, dict) else data
    log(f'{len(feats)} Features insgesamt')
    if feats:
        sample = dict(feats[0].get('properties') or {})
        log('Beispiel-Properties:', json.dumps(sample, ensure_ascii=False)[:1500])
    out = []
    skipped = {'land': 0, 'status': 0, 'aktivitaet': 0, 'km': 0, 'name': 0, 'geom': 0}
    for f in feats:
        p = f.get('properties') or {}
        if p.get('type') not in (None, 'skiArea'):
            continue
        pts = coords_of(f.get('geometry'))
        pts = [q for q in pts if isinstance(q, (list, tuple)) and len(q) >= 2]
        if not pts:
            skipped['geom'] += 1
            continue
        lons = [q[0] for q in pts]
        lats = [q[1] for q in pts]
        lat = sum(lats) / len(lats)
        lon = sum(lons) / len(lons)
        c, region, locality = country_of(p)
        s, w, n, e = BBOX
        in_box = s <= lat <= n and w <= lon <= e
        foreign = False
        if c:
            if c not in COUNTRIES:
                if not in_box:
                    skipped['land'] += 1
                    continue
                foreign = True  # Grenzgebiet: nur behalten, wenn kuratiert (z. B. Nassfeld)
        elif not in_box:
            skipped['land'] += 1
            continue
        status = p.get('status')
        if status and status not in ('operating',):
            skipped['status'] += 1
            RAW.append((p.get('name') or '?', lat, lon, 'status', round(dh_km, 1) if 'status' in ('km', 'name') else None))
            continue
        acts = p.get('activities') or []
        km, lifts, gond, mn, mx = run_stats(p)
        dh_km = km['e'] + km['i'] + km['a'] + km['o']
        if acts and 'downhill' not in acts and dh_km <= 0:
            skipped['aktivitaet'] += 1
            RAW.append((p.get('name') or '?', lat, lon, 'aktivitaet', round(dh_km, 1) if 'aktivitaet' in ('km', 'name') else None))
            continue
        if dh_km < MIN_KM:
            skipped['km'] += 1
            RAW.append((p.get('name') or '?', lat, lon, 'km', round(dh_km, 1) if 'km' in ('km', 'name') else None))
            continue
        name = (p.get('name') or '').strip()
        if not name:
            skipped['name'] += 1
            RAW.append((p.get('name') or '?', lat, lon, 'name', round(dh_km, 1) if 'name' in ('km', 'name') else None))
            continue
        websites = p.get('websites') or []
        if isinstance(websites, str):
            websites = [websites]
        sources = p.get('sources') or []
        osm = None
        for s in sources:
            if isinstance(s, dict) and s.get('type') == 'openstreetmap':
                osm = s.get('id')
                break
        out.append({
            'id': str(p.get('id') or f.get('id') or ''),
            'n': name,
            'c': c or '',
            'r': region or '',
            'loc': locality or '',
            'lat': round(lat, 5),
            'lon': round(lon, 5),
            'bb': [round(min(lats), 4), round(min(lons), 4), round(max(lats), 4), round(max(lons), 4)],
            'km': round(dh_km, 1),
            'ke': round(km['e'], 1),
            'ki': round(km['i'], 1),
            'ka': round(km['a'], 1),
            'kf': round(km['f'], 1),
            'li': lifts,
            'lg': gond,
            'mn': int(mn) if mn is not None else None,
            'mx': int(mx) if mx is not None else None,
            'web': websites[0] if websites else '',
            'wd': p.get('wikidataID') or p.get('wikidata_id') or '',
            'osm': osm or '',
            '_foreign': foreign,
        })
    log('übersprungen:', skipped)
    # Doppelte (gleicher Name, < 3 km) zusammenfassen
    out.sort(key=lambda a: -a['km'])
    keep = []
    for a in out:
        dup = False
        for b in keep:
            if norm(a['n']) == norm(b['n']) and hav(a['lat'], a['lon'], b['lat'], b['lon']) < 3:
                dup = True
                break
        if not dup:
            keep.append(a)
    log(f'{sum(1 for a in keep if not a["_foreign"])} Skigebiete in DE/AT (≥ {MIN_KM} km Piste), '
        f'{sum(1 for a in keep if a["_foreign"])} Grenzgebiete')
    return keep


def apply_curated(areas, report):
    cur = json.load(open(CURATED, encoding='utf-8'))
    best = {}  # area index -> (dist, entry)
    for e in cur['entries']:
        keys = e.get('keys') or []
        r = max(e.get('r', 10), 6)
        cands = []
        for i, a in enumerate(areas):
            if a['_foreign'] and not e.get('foreign'):
                continue
            d = hav(e['lat'], e['lon'], a['lat'], a['lon'])
            if d <= r:
                cands.append((d, i))
        matched = []
        for d, i in cands:
            nn = norm(areas[i]['n'])
            for k in keys:
                if k.startswith('='):
                    if nn.strip() == norm(k[1:]).strip():
                        matched.append((d, i))
                        break
                elif norm(k).strip() in nn:
                    matched.append((d, i))
                    break
        how = 'Name'
        if not matched:
            near = [(d, i) for d, i in cands if d <= 1.5 and areas[i]['km'] >= 5]
            if near:
                near.sort(key=lambda x: -areas[x[1]]['km'])
                matched = [near[0]]
                how = 'NÄCHSTES'
        if not matched and e.get('manual'):
            m = dict(e['manual'])
            lat, lon = m['lat'], m['lon']
            areas.append({
                'id': 'manual:' + e['name'], 'n': m['n'], 'c': m.get('c', 'AT'), 'r': m.get('r', ''), 'loc': '',
                'lat': lat, 'lon': lon, 'bb': [lat - 0.03, lon - 0.04, lat + 0.03, lon + 0.04],
                'km': m['km'], 'ke': 0, 'ki': 0, 'ka': 0, 'kf': 0, 'li': m.get('li', 0), 'lg': 0,
                'mn': m.get('mn'), 'mx': m.get('mx'), 'web': m.get('web', ''), 'wd': '', 'osm': '',
                '_foreign': False,
            })
            matched = [(0.0, len(areas) - 1)]
            how = 'MANUELL'
        if not matched:
            near = sorted((hav(e['lat'], e['lon'], la, lo), n, why, k) for n, la, lo, why, k in RAW)[:4]
            hint = '; '.join(f'{n} {d:.1f} km [{why} {k if k is not None else ""}]' for d, n, why, k in near if d < 20)
            report.append(f'FEHLT     {e["name"]}' + (f'   (in der Nähe verworfen: {hint})' if hint else ''))
            continue
        for d, i in matched:
            old = best.get(i)
            if old is None or d < old[0]:
                best[i] = (d, e)
        report.append(f'{how:9} {e["name"]}  ->  ' + ', '.join(f'{areas[i]["n"]} ({d:.1f} km)' for d, i in matched))
    for i, (d, e) in best.items():
        a = areas[i]
        if e.get('price') is not None:
            a['p'] = e['price']
        if e.get('note'):
            a['pn'] = e['note']
        if e.get('glacier'):
            a['gl'] = True
        a['pv'] = e['name']
        if a['_foreign']:
            a['_foreign'] = False
            a['c'] = e.get('country', 'AT')


def load_cams(path):
    raw = open(path, 'rb').read()
    data = json.loads(raw)
    lst = None
    if isinstance(data, dict):
        for k in ('cams', 'webcams', 'list', 'data'):
            if isinstance(data.get(k), list):
                lst = data[k]
                break
        if lst is None:
            vals = [v for v in data.values() if isinstance(v, dict)]
            if vals:
                lst = vals
    elif isinstance(data, list):
        lst = data
    lst = lst or []
    if lst:
        log('Beispiel-Webcam:', json.dumps(lst[0], ensure_ascii=False)[:600])
    cams = []
    for c in lst:
        if not isinstance(c, dict):
            continue
        cid = c.get('id') or c.get('name') or c.get('wc')
        lat = num(c.get('latitude') if c.get('latitude') is not None else c.get('lat'))
        lon = num(c.get('longitude') if c.get('longitude') is not None else c.get('lon') or c.get('lng'))
        if not cid or lat is None or lon is None:
            continue
        if str(c.get('offline', '')).lower() in ('1', 'true') or c.get('hidden') in (1, True):
            continue
        title = c.get('title') or c.get('name') or cid
        cams.append({'id': str(cid), 't': str(title), 'lat': lat, 'lon': lon,
                     'el': num(c.get('elevation') or c.get('height') or c.get('alt'))})
    log(f'{len(cams)} Webcams geladen')
    return cams


def attach_cams(areas, cams):
    n = 0
    for a in areas:
        s, w, nn, e = a['bb']
        pad = 0.04
        near = []
        for c in cams:
            inside = (s - pad) <= c['lat'] <= (nn + pad) and (w - pad * 1.5) <= c['lon'] <= (e + pad * 1.5)
            d = hav(a['lat'], a['lon'], c['lat'], c['lon'])
            if inside or d <= 6:
                near.append((d, c))
        near.sort(key=lambda x: x[0])
        if near:
            a['cams'] = [{'id': c['id'], 't': c['t'], 'd': round(d, 1)} for d, c in near[:6]]
            n += 1
    log(f'{n} Skigebiete mit Webcams')


def main():
    os.makedirs(os.path.join(ROOT, 'work'), exist_ok=True)
    area_path = sys.argv[1] if len(sys.argv) > 1 else None
    cam_path = sys.argv[2] if len(sys.argv) > 2 else None
    if not area_path:
        area_path = os.path.join(ROOT, 'work', 'ski_areas.geojson')
        last = None
        for u in AREA_URLS:
            try:
                log('lade', u)
                open(area_path, 'wb').write(fetch(u))
                last = None
                break
            except Exception as ex:  # noqa
                last = ex
                log('  Fehler:', ex)
        if last:
            raise SystemExit('Skigebiete konnten nicht geladen werden')
    areas = load_areas(area_path)
    if sum(1 for a in areas if not a['_foreign']) < 50:
        raise SystemExit(f'Zu wenige Skigebiete ({len(areas)}) – Datenformat prüfen')

    report = []
    apply_curated(areas, report)

    if not cam_path:
        cam_path = os.path.join(ROOT, 'work', 'webcams.json')
        for u in CAM_URLS:
            try:
                log('lade', u)
                open(cam_path, 'wb').write(fetch(u, timeout=60))
                break
            except Exception as ex:  # noqa
                log('  Webcams nicht verfügbar:', ex)
                cam_path = None
    if cam_path and os.path.exists(cam_path):
        try:
            attach_cams(areas, load_cams(cam_path))
        except Exception as ex:  # noqa
            log('  Webcams übersprungen:', ex)

    areas = [a for a in areas if not a.pop('_foreign')]
    areas.sort(key=lambda a: a['n'].lower())
    payload = {
        'v': 1,
        'areas': areas,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with gzip.open(OUT, 'wt', encoding='utf-8') as f:
        json.dump(payload, f, ensure_ascii=False, separators=(',', ':'))
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write('Zuordnung Preise/Gletscher (tool/curated.json -> OpenSkiMap)\n\n')
        f.write('\n'.join(report) + '\n')
        f.write(f'\nSkigebiete gesamt: {len(areas)}\n')
        f.write(f'mit Preis: {sum(1 for a in areas if a.get("p"))}\n')
        f.write(f'Gletscher: {sum(1 for a in areas if a.get("gl"))}\n')
        f.write(f'mit Webcams: {sum(1 for a in areas if a.get("cams"))}\n')
    log(open(REPORT, encoding='utf-8').read())
    log('geschrieben:', OUT, os.path.getsize(OUT), 'Bytes')


if __name__ == '__main__':
    main()
