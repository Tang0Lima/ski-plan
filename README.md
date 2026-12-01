# Ski-Planer

Android-App (Flutter): Skigebiete in **Deutschland und Österreich** auf einer Karte – mit Bewertung, welches Gebiet sich für das nächste Wochenende (oder einen gewählten Tag) am meisten lohnt.

## Funktionen
- Karte mit allen Skigebieten (OpenSkiMap/OpenStreetMap), Marker mit Namen und Score (0–100, farbig)
- Pisten & Lifte als zuschaltbares Overlay (waymarkedtrails.org), Standard- oder Topo-Karte
- Ranking „Beste Skigebiete“ für Wochenende / heute / morgen / eigenen Zeitraum
  - Schneelage Berg + Tal, Neuschnee der letzten 3 Tage, Sonne, Niederschlag, Wind, Temperatur, Gebietsgröße
  - optional mit Fahrzeit vom Standort oder einer Adresse (OSRM)
- Filter: Entfernung, Pistenkilometer, Gipfelhöhe, Preis, Gletscher, wahrscheinlich geöffnet, Favoriten, Länder; Sortierung
- Detailfenster: Pisten-km nach Schwierigkeit, Lifte, Höhe von–bis, Tageskarte, typische Saison, Schneehöhen, Neuschnee, 10-Tage-Wetter (Berg/Tal), Webcams, Links zu Live-Schneebericht, Pistenplan, Lawinenlage, Route

## Datenquellen
- Skigebiete: OpenSkiMap (© OpenStreetMap-Mitwirkende, ODbL) – monatlich per Workflow „Skigebiet-Daten erneuern“
- Preise: Österreich urlaubshamster.at (Skipass-Preise 2026/27), Deutschland Preisvergleich 2026/27 → `tool/curated.json`
- Wetter + Schneehöhe (Modell): Open-Meteo, kein API-Schlüssel
- Fahrzeit: OSRM-Demoserver
- Webcams: foto-webcam.eu

Live-Daten zu offenen Pisten/Liften gibt es nicht frei – die App verlinkt dafür auf den Schneebericht.

## Build
GitHub Actions baut bei jedem Push auf `main` eine signierte APK und veröffentlicht sie als Release (`v1.0.<Lauf>`). Updates per Obtainium.
