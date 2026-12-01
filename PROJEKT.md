# Projektgedächtnis Ski-Planer

## Ziel (Wunsch vom 01.12.2026)
- Vor dem Wochenende das beste Skigebiet finden.
- Karte DE + AT mit Skigebieten als Marker mit Namen, Pisten zuschaltbar.
- Filter: Pistenkilometer, Höhe, Gletscher, Entfernung vom Standort oder Adresse, Qualität für den Zeitraum (meist nächstes Wochenende), geöffnet, Preis.
- Gebiet antippen: Pisten-km (gesamt vs. offen), Saisondauer, Preis, Lifte (gesamt/aktiv), Höhe von–bis, Schneelage, Webcams, Pistenplan, Wetter bis 1 Woche inkl. Schneefall.
- Schick und leicht bedienbar, Apple HIG als Design-Grundlage.

## Entscheidungen
- Flutter 3.27.4 (CI gepinnt), flutter_map 7.0.2, android/ im Repo (wie METAR-Map), Keystore keystore/ski-planer.jks (Alias skiplaner), Passwort im Workflow.
- Skigebiete aus OpenSkiMap `ski_areas.geojson` (Status operating, Abfahrt ≥ 1 km, Länder AT/DE) → assets/areas.json.gz.
  Build erzeugt die Datei selbst, falls sie fehlt; Workflow „Skigebiet-Daten erneuern“ monatlich.
- Preise/Gletscher kuratiert in tool/curated.json (ungefähre Koordinate + Namensschlüssel), Zuordnung in tool/match_report.txt prüfen.
- Wetter/Schnee live aus Open-Meteo (2 Höhen je Gebiet: Berg ≈ 85 % der Höhe, Tal), 40 Gebiete pro Anfrage, Cache 3 h.
- Fahrzeit über OSRM-Table für die Top 30.
- Offene Pisten/Lifte live: keine freie Quelle (bergfex & Co. ohne API, Scraping nicht erlaubt) → Schätzung „wahrscheinlich offen“ aus typischer Saison + Schneemodell, Links zum Schneebericht.
- Saison: Schätzung aus Gipfelhöhe/Gletscher (keine Betreiberdaten).
- Score: 30 % Schnee, 15 % Neuschnee (3 Tage vorher), 30 % Wetter, 25 % Größe, Abzüge Wärme/Saison; „Beste Wahl“ zieht 1 Punkt je 20 min Fahrzeit ab (abschaltbar).
- Gelernt aus alten Projekten: OSM-Standardkacheln (CARTO braucht Key), Inhalte nie hinter der Navigationsleiste, Fenster frei verschiebbar mit gemerkter Höhe, Daten in CI erzeugen statt Overpass live.

## Offen / Ideen
- Kuratierte Preisliste erweitern (Bayern/Allgäu kleinere Gebiete).
- Ggf. Schweiz/Südtirol ergänzen.
