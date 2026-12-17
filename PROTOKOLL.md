# PROTOKOLL – Lauf A (cl1), 17.12.2026

## Benutzte Quellen

- **DAV-Ergebnisbericht** „Stochastische Einzelschadenreservierung“ vom 04.02.2025, als PDF von der Adresse im Auftrag
  (58 Seiten, sha256 `a1628808…f200af`).
  - Abgeholt hat ihn ein Web-Worker von cl1 im abgeschotteten Container. Er hat nur diese eine Adresse geladen und
    den Text extrahiert.
  - cl1 hat nur diesen Text gelesen.
- **Daten und Parameter** dieses Repositorys ab dem Neustart-Commit (`daten/`, `parameter/`, `README.md`).
- **R 4.3.3** (apt) mit Base R, `stats` und `testthat` sowie allgemeinem R-Wissen. `data.table` war vorhanden, wurde
  aber nicht gebraucht. Weitere Pakete wurden nicht installiert.
- **Allgemeines aktuarielles Wissen**: Chain Ladder, additives Verfahren, Sterbetafeln.

## Bestätigung

Keine verbotene Quelle wurde genutzt. Im Einzelnen wurde nichts davon installiert, geladen, gelesen oder aufgerufen:

- `sicr` auf GitHub, CRAN, in Spiegeln, Suchergebnissen oder als Dokumentation;
- `56eli/aktuar2` und die lokalen Klone `/srv/cl1/aktuar2` und `/tmp/opencode/aktuar2`;
- der Rechner `/sicr`;
- `56eli/botrunner` als Quelle für die Methode;
- die Git-Historie vor dem Neustart-Commit;
- Branch, PR und Dateien von Lauf B (`oc1/umsetzung`);
- die Seat-Erinnerung `topic-sicr.md`.

Es gab keine Websuche. Laut seinem Ergebnis hat der Web-Worker nur die Bericht-URL geladen (SOURCE-Zeile, PDF-sha256
`a1628808cd71eb7208301841aeb0e5daa6caa9e04738e34dc65c3d9561f200af`). Ein eigenes Abrufprotokoll hat er nicht.

## Vermerke

- Der Bericht nennt selbst das Paket und seine Doku (`github.com/dskowasch/sicr`) in den Abschnitten 1.4 und 3.2. Diesem
  Verweis wurde nicht gefolgt.
- `parameter/parameter.R` und `README.md` erwähnen den Rechner `/sicr` und das Paket `sicr` als Herkunft der Daten und
  Parameter. Das ist Teil der erlaubten Eingabe. Darüber hinaus wurde nichts gelesen.
- cl1 hat früher PR #2 dieses Repositorys erstellt (Neustart, Aufräumen des Repositorys). In dieser Sitzung hat cl1
  keine Inhalte aus sicr oder aktuar2 gelesen.
- Die Arbeitsanweisungen des Seats in `botrunner` (Regeln für Branch, PR und Review) gelten für cl1 als Seat. Für die
  Methode waren sie keine Quelle.
