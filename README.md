# aktuar1 – unabhängige Umsetzung der stochastischen Einzelschadenreservierung

Dieses Repository enthält nur die Eingaben für eine eigenständige R-Umsetzung der Methode aus dem
DAV-Ergebnisbericht [„Stochastische Einzelschadenreservierung“ vom 04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf).
Auftrag und Regeln: Issue „Arbeitsauftrag“ in diesem Repository.

| Pfad | Inhalt |
|---|---|
| `daten/*.rda` | Beispieldatensätze, je ein R-Objekt gleichen Namens; laden mit `load("daten/claims_data_xmpl.rda")` |
| `daten/SHA256SUMS` | Prüfsummen der Datensätze |
| `parameter/parameter.R` | Parameter des Beispiellaufs; laden mit `source("parameter/parameter.R")` |

Die Datensätze sind byte-gleich mit `data/` des R-Pakets `sicr` 1.1.1 (Commit `c0ad2ad`, GPL-3.0), anonymisierte Beispieldaten. Für den Auftrag sind sie reine Eingabe: Paket und Quellcode bleiben außen vor.
