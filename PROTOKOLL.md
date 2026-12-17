# PROTOKOLL – Quellen, Ablauf und Nachweise

Stand: 2026-12-17 (UTC). Branch `oc1/umsetzung`, Basis: aktueller `origin/main`
(`0924a06` Merge pull request #2 from 56eli/cl1/neustart, flacher Klon mit `--depth 1`).

## Benutzte Quellen

1. **Issue #3** `https://github.com/56eli/aktuar1/issues/3` (Arbeitsauftrag, per
   `~/bin/gh issue view 3 --repo 56eli/aktuar1` gelesen; keine Kommentare vorhanden).
2. **DAV-Ergebnisbericht** „Stochastische Einzelschadenreservierung“ vom 04.02.2025,
   heruntergeladen von
   `https://aktuar.de/content/PDF/Fachwissen/2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf`
   nach `/tmp/opencode/issue-loop/56eli-aktuar1-3-20261217T110902Z/dav/dav.pdf`
   (58 Seiten, SHA-256
   `a1628808cd71eb7208301841aeb0e5daa6caa9e04738e34dc65c3d9561f200af`); Text mit
   `pdftotext -layout` gelesen.
3. **Repository-Eingaben** aus `origin/main`:
   `daten/*.rda`, `daten/SHA256SUMS`, `parameter/parameter.R`, `README.md`.
   Prüfsummen mit `sha256sum -c SHA256SUMS` in `daten/` geprüft: alle 12 Dateien `OK`.
4. **Allgemeine R-Dokumentation / Basiswissen** zu R 4.3.3 (`stats`, `utils`, `testthat`) und
   allgemeines aktuarielles Fachwissen. Keine Pakete installiert oder verwendet außer den
   vorhandenen `testthat` 3.2.1 (Tests) und Base R; `data.table` 1.14.10 ist installiert, wurde
   aber nicht benötigt.
5. **Run-Kontext** `/tmp/opencode/issue-loop/56eli-aktuar1-3-20261217T110902Z/state.md` und
   `prompt-worker-1.md` (nur Auftrag/Scope/prerequisite; keine Umsetzung eines anderen Laufs).

## Bestätigung zur Unabhängigkeit

- **Kein `sicr`**: Das Paket wurde nicht installiert, nicht geladen und sein Quellcode,
  Dokumentation oder Vignetten wurden weder auf GitHub (`dskowasch/sicr`) noch auf CRAN, in
  Spiegeln oder über Suchmaschinen aufgerufen. Dem Verweis im DAV-Bericht wurde nicht gefolgt.
- **Keine andere Umsetzung derselben Methode**: `56eli/aktuar2`, der Rechner
  `tanjaki.duckdns.org/sicr`, `56eli/botrunner` und fremde Nachbauten wurden nicht gelesen oder
  verwendet.
- **Keine Git-Historie vor dem Neustart-Commit**: Der Klon erfolgte mit `git clone --depth 1`
  vom aktuellen `main` (`0924a06`); es wurden keine älteren Commits, `git log -p` oder
  `git show` ausgeführt.
- **Keine Einsicht in den anderen Lauf**: Der Branch `cl1/umsetzung`, dessen PR, Kommentare oder
  Dateien wurden nicht gelesen; ebenso keine Seat-Erinnerungen oder lokalen Klone wie
  `/srv/cl1/aktuar2` oder `/tmp/opencode/aktuar2`.
- **Unbeabsichtigte Sichtkontakte**: Ein `ls` des übergeordneten Verzeichnisses `/tmp/opencode`
  zeigte u. a. die Namen benachbarter Verzeichnisse (darunter `aktuar2`). Es wurden keine Inhalte
  daraus geöffnet oder gelesen. Kein `sicr`-Material wurde gesichtet.
- Issue #3 wurde nicht kommentiert; es wurde kein PR gemerged.

## Reproduzierbarkeit und Messungen

Umgebung: R 4.3.3 (2024-02-29), testthat 3.2.1, Linux (ARM64-Host br1, R aus apt).

### Vollständiger Lauf (Einstiegsskript, feste Parameter `n = 1`, `seed = 42`)

```sh
cd /tmp/opencode/aktuar1-issue3-oc1
Rscript R/einstieg.R
```

Ausgabe (2026-12-17T11:57:55Z und Wiederholung 11:58:53Z):

```text
Lauf abgeschlossen (n = 1 , seed = 42 )
Bewertungsjahr: 2023
Schaeden: 3142 davon Gross: 788 Sonder: 0
Pool-Beobachtungen: regular = 3334 , tail = 2752
Brutto-Cashflow-Zeilen: 3306 , Summe: 134261427
Laufzeit (s): 57.28 (Folgelauf 24.06)
```

Die Wiederholung mit demselben Seed ergab byte-identische CSVs
(`sha256sum ergebnisse/*.csv`); brutto, zediert und netto haben jetzt jeweils 3306 Datenzeilen
(dieselbe Schlüsselmenge, auch Zeilen mit gerundetem Betrag 0.00 bleiben erhalten):

```text
871c533dfefc193e811b7dff381f221429eaebbf8d00645f70ff89db76ad39f7  ergebnisse/cashflows_brutto.csv
21a0dea392c15ad12df8dc11aa2463201d406f2484df0aacd13b0b390ed0fba1  ergebnisse/cashflows_netto.csv
84452db9f79373c2786a46f4fe486067ab4dc44ab79bd56b57d6c36cf7bef39e  ergebnisse/cashflows_zediert.csv
8566b8a26818d161eb200a19ce89996b06a66db0d93ae5879a6660ec6b16d791  ergebnisse/zusammenfassung.csv
```

### Tests

```sh
Rscript tests/testthat.R
```

Ergebnis (Exit-Code 0, 2026-12-17T11:57:09Z, nach Fixrunde 1):

```text
01-indizes: ............
02-datenaufbereitung: ..............
03-renten: ................
04-basis: .............
05-grossschaeden: ..............
06-spaetgrossschaeden: .........
07-rueckversicherung: ............
08-endtoend: .......................

══ DONE ════════════════════════════════════════════════════════════════════════
```

Die 25 `test_that`-Fälle decken Indexierung/Normierung, Jahresraster und Methode 3,
Sonderschaden-Kennzeichnung, Sterbetafel/Altersverschiebung, deterministische und stochastische
Renten, Basis-Chain-Ladder, Regel-/Nachlaufpool und Tail-Skalierung, additives
Spätgroßschadenmodell, Rückversicherung, Erhalt von Nullzeilen in der Aggregation sowie die
End-to-End-Ausgabe und Reproduzierbarkeit ab.

### Can-fail-Nachweis (bewusste Fehlumsetzung in einer Scratch-Kopie)

In einer Kopie unter `/tmp/opencode/aktuar1-issue3-oc1-mut` (nicht im PR-Worktree) wurde eine
Kernregel absichtlich verletzt: In `R/02_datenaufbereitung.R` wurde die Zuordnung der Zahlung im
Jahr des Großwerdens von `Calendar_year < t0` (Großschaden) auf `Calendar_year <= t0` (Basis)
geändert. Befehl und Ergebnis:

```sh
cd /tmp/opencode/aktuar1-issue3-oc1-mut
# Mutation: '< t0' -> '<= t0' in add_basis_payment_flags()
Rscript tests/testthat.R
# exit_code=1
```

```text
02-datenaufbereitung: ..........1...
...
── 1. Failure ('test-02-datenaufbereitung.R:47:3'): Methode 3 ordnet die Zahlung
lrows$is_basis_payment not equal to c(TRUE, FALSE, FALSE).
1 element mismatch
══ DONE ════════════════════════════════════════════════════════════════════════
Error: Test failures
Execution halted
```

Damit ist gezeigt, dass die Suite eine bewusst falsch umgesetzte Kernregel (Methode-3-Zuordnung
der Zahlung im Jahr des Großwerdens) erkennt. Die Scratch-Kopie wurde ausschließlich für diesen
Nachweis verwendet; der PR-Worktree enthält die korrekte Fassung.

Zusätzlich wurde in einer frischen Scratch-Kopie (`...-mut-r1-zero`) der Filter
`out <- out[abs(out$Betrag) > 0, ]` in `R/08_cashflows.R` wieder eingebaut. `Rscript
tests/testthat.R` endete mit Exit-Code 1; `test-08-endtoend.R:42-43` schlug fehl
(`aggregate_cashflow_view behaelt Zeilen mit Betrag 0.00`: `nrow(v) not equal to 1L`). Damit ist
auch die Nullzeilen-Regression der Fixrunde 1 abgesichert.

## Datenschutz / Secrets

Es wurden keine Secrets, Tokens oder Dateien aus `~/.secrets` gelesen, ausgegeben oder in Git
aufgenommen. Die Daten sind die anonymisierten Beispieldaten aus `daten/`.
