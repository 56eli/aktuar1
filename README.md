# aktuar1 – unabhängige Umsetzungen der stochastischen Einzelschadenreservierung im Vergleich

**Status: abgeschlossen.** Wie die aktuar-Repositories zusammenhängen, steht in der
[Projektkarte](https://github.com/56eli/aktuar4/blob/main/doku/PROJEKTKARTE.md).
Abgeglichen am 2026-12-19 mit `main` `115b325`.

Zwei Agenten haben die Methode aus dem DAV-Ergebnisbericht [„Stochastische Einzelschadenreservierung“ vom
04.02.2025](https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf)
unabhängig voneinander in R umgesetzt, nur aus Bericht und Beispieldaten, ohne den Code von sicr. Beide
Umsetzungen werden mit sicr 1.1.1 verglichen.

**Vergleichsseite:** [56eli.github.io/aktuar1](https://56eli.github.io/aktuar1/)

| | Umsetzung | Stand | Brutto-Reserve, Mittel (Mio. €) |
|---|---|---|---:|
| A | sicr 1.1.1 | Commit `c0ad2ad` | 125,33 |
| C | cl1 | Branch [`cl1/umsetzung`](https://github.com/56eli/aktuar1/tree/cl1/umsetzung), `215ff12` | 163,82 |
| D | oc1 | Branch [`oc1/umsetzung`](https://github.com/56eli/aktuar1/tree/oc1/umsetzung), `e311078` | 136,46 |

Seeds 1–30, je eine Simulation; Quelle [`vergleich/ergebnisse/gesamt.csv`](vergleich/ergebnisse/gesamt.csv).
C und D bleiben als Referenz auf ihren Branches und werden nicht nach `main` übernommen.

| Pfad | Inhalt |
|---|---|
| [`vergleich/methodenmatrix.md`](vergleich/methodenmatrix.md) | Methodenvergleich A/C/D mit Belegstellen |
| [`vergleich/ergebnisse/`](vergleich/ergebnisse/STAND.txt) | Ergebnistabellen und verglichene Stände |
| `vergleich/R/` | Auswertung und Läufe |
| `docs/` | Quelle der Vergleichsseite |
| `daten/*.rda`, `parameter/parameter.R` | Eingaben: Beispieldaten aus sicr 1.1.1 (byte-gleich, GPL-3.0) und Parameter des Beispiellaufs |
