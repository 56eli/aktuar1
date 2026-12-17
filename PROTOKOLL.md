# PROTOKOLL – Quellen, Ablauf und Nachweise

Stand: 2026-12-17 (UTC). Branch `oc1/umsetzung`, Basis: aktueller `origin/main`
(`0924a06` Merge pull request #2 from 56eli/cl1/neustart, flacher Klon mit `--depth 1`).
Nachtrag Issue #6 (Fixrunde 2): `n`-Pfade und XL-Historie vor 2024 behoben, PR #5 bleibt offen.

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
6. **Issue #6** `https://github.com/56eli/aktuar1/issues/6` (Fixauftrag zu PR #5, per
   `~/bin/gh issue view 6 --repo 56eli/aktuar1` gelesen; keine Kommentare gelesen). Die
   beschreibenden Verweise auf `sicr` wurden nicht zum Nachschlagen genutzt; die Umsetzung
   folgt ausschließlich dem Issue-Wortlaut, dem DAV-Bericht und dem vorhandenen Repo-Code.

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
  daraus geöffnet oder gelesen. Kein `sicr`-Material wurde gesichtet. Auch bei Fixrunde 2
  (Issue #6) wurden weder `sicr` noch der andere Lauf noch dessen Dateien/Kommentare gelesen.
- Issue #3 und Issue #6 wurden nicht kommentiert; es wurde kein PR gemerged.

## Reproduzierbarkeit und Messungen

Umgebung: R 4.3.3 (2024-02-29), testthat 3.2.1, Linux (ARM64-Host br1, R aus apt).

### Vollständiger Lauf (Einstiegsskript, feste Parameter `n = 1`, `seed = 42`)

```sh
cd /tmp/opencode/aktuar1-issue3-oc1
Rscript R/einstieg.R
```

Ausgabe (2026-12-17, Fixrunde 2 nach Issue #6):

```text
Lauf abgeschlossen (n = 1 , seed = 42 )
Bewertungsjahr: 2023
Schaeden: 3142 davon Gross: 788 Sonder: 0
Pool-Beobachtungen: regular = 3334 , tail = 2752
Brutto-Cashflow-Zeilen: 3306 , Summe: 134261427
Laufzeit (s): 23.58
```

Die Wiederholung mit demselben Seed ergab byte-identische CSVs (`sha256sum ergebnisse/*.csv`);
brutto, zediert und netto haben jeweils 3306 Datenzeilen (dieselbe Schlüsselmenge, auch Zeilen
mit gerundetem Betrag 0.00 bleiben erhalten). Die Bruttosicht ist gegenüber Fixrunde 1
unverändert; zediert/netto und die Zusammenfassung ändern sich durch die XL-Historie
(zediert 41.514.370 EUR, netto 92.747.057 EUR; zuvor zediert 40.318.503 EUR, netto 93.942.924 EUR):

```text
871c533dfefc193e811b7dff381f221429eaebbf8d00645f70ff89db76ad39f7  ergebnisse/cashflows_brutto.csv
b5c2150e1da1b575e92501854ba888eb657889ea49794abf31247a61f816075c  ergebnisse/cashflows_netto.csv
3179ad97b454dc9ba9b9aa0776ad289e4cf47e01c2a40e0944d1d50f60cd82d6  ergebnisse/cashflows_zediert.csv
df1c5345ec32f3c1f65eb9898e879dad5a085997580dcc8fcf297245672392f6  ergebnisse/zusammenfassung.csv
```

### Tests

```sh
Rscript tests/testthat.R
```

Ergebnis (Exit-Code 0, 2026-12-17, nach Fixrunde 2):

```text
01-indizes: ............
02-datenaufbereitung: ..............
03-renten: ................
04-basis: .............
05-grossschaeden: ..............
06-spaetgrossschaeden: .........
07-rueckversicherung: ......................
08-endtoend: .................................

══ DONE ════════════════════════════════════════════════════════════════════════
```

Die 29 `test_that`-Fälle decken Indexierung/Normierung, Jahresraster und Methode 3,
Sonderschaden-Kennzeichnung, Sterbetafel/Altersverschiebung, deterministische und stochastische
Renten, Basis-Chain-Ladder, Regel-/Nachlaufpool und Tail-Skalierung, additives
Spätgroßschadenmodell, Rückversicherung inklusive historischer XL-Kumulierung und ihrer
End-to-End-Verdrahtung in `run_simulation()`, Erhalt von Nullzeilen in der Aggregation sowie die
End-to-End-Ausgabe, Reproduzierbarkeit und die Mittelung über `n` Pfade ab.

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
tests/testthat.R` endete mit Exit-Code 1; `test-08-endtoend.R:51-60` (Assertions
`:58-59`) schlug fehl (`aggregate_cashflow_view behaelt Zeilen mit Betrag 0.00`:
`nrow(v) not equal to 1L`). Damit ist auch die Nullzeilen-Regression der Fixrunde 1
abgesichert.

### Can-fail-Nachweis Fixrunde 2 (Issue #6)

Beide neuen Tests wurden in getrennten Scratch-Kopien (`/tmp/opencode/aktuar1-issue6-mut-n`,
`/tmp/opencode/aktuar1-issue6-mut-xl`, nicht im PR-Worktree) gegen bewusst entfernte Logik
geprüft:

1. `n`-Pfad-Test: In `R/08_cashflows.R` wurde `set.seed(as.integer(seed0 + p - 1L))` zu
   `set.seed(as.integer(seed0))` geändert (alle Pfade gleicher Seed). `Rscript tests/testthat.R`
   endete mit Exit-Code 1; `test-08-endtoend.R:42-43` schlug fehl:
   `isTRUE(all.equal(res1$brutto, res2$brutto)) is not FALSE` und analog für die Summe.
2. XL-Historie-Test: In `R/07_rueckversicherung.R` wurde die Bedingung
   `if (!is.null(history) && nrow(history) > 0L)` durch `if (FALSE && ...)` ersetzt (Historie
   ignoriert). `Rscript tests/testthat.R` endete mit Exit-Code 1; `test-07-rueckversicherung.R:96-97`
   schlugen fehl: `out$Betrag_zediert not equal to 6` (`[1] 2 - 6 == -4`) und
   `out$Betrag_netto not equal to 4` (`[1] 8 - 4 == 4`).
3. Review-Nachtrag Verdrahtung: In `R/08_cashflows.R` wurde `history = history` aus dem
   `apply_reinsurance()`-Aufruf in `run_simulation()` entfernt. `Rscript tests/testthat.R`
   endete mit Exit-Code 1; `test-08-endtoend.R:108-109` schlugen fehl:
   `res$zediert$Betrag not equal to 6` (`[1] 2 - 6 == -4`) und `res$netto$Betrag not equal to 4`
   (`[1] 8 - 4 == 4`).

## Datenschutz / Secrets

Es wurden keine Secrets, Tokens oder Dateien aus `~/.secrets` gelesen, ausgegeben oder in Git
aufgenommen. Die Daten sind die anonymisierten Beispieldaten aus `daten/`.
