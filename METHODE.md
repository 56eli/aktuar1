# METHODE – unabhängige R-Umsetzung der stochastischen Einzelschadenreservierung

Grundlage ist ausschließlich der DAV-Ergebnisbericht „Stochastische Einzelschadenreservierung“
vom 04.02.2025 (`2025-02-04_DAV_SV_EB_Stochastische_Einzelschadenreservierung.pdf`) sowie die
Eingaben in `daten/` und `parameter/parameter.R`. Der Code liegt unter `R/`, das Einstiegsskript
ist `R/einstieg.R`. Der gesamte Rechencode läuft in R 4.3.3 mit Base R (`stats`, `utils`);
zusätzliche Pakete werden für die Berechnungen nicht benötigt. Die Testsuite verwendet das im
Repository/der Umgebung vorhandene `testthat` (siehe `PROTOKOLL.md`).

## Aufbau des Codes

| Datei | Inhalt |
|---|---|
| `R/00_utils.R` | Hilfsfunktionen (Geschlechtsnormierung, RDA-Laden, Sortierung) |
| `R/01_indizes.R` | Indexreihe, Übergangsfaktoren, Indexierung, Reserveklassen |
| `R/02_datenaufbereitung.R` | Jahresraster je Schaden, Abgrenzung Basis/Groß/Sonder (2.2, 2.5) |
| `R/03_renten.R` | Sterbetafel, Altersverschiebung, Renten-Cashflows (2.3.2, 2.4.6, 2.4.7) |
| `R/04_basis.R` | Chain-Ladder der Basisschäden, Basisschaden-Renten |
| `R/05_grossschaeden.R` | Pools, Nachlaufpool, Sampling der bekannten Großschäden |
| `R/06_spaetgrossschaeden.R` | additives Anzahlmodell und Sampling der Spätgroßschäden (2.4.5) |
| `R/07_rueckversicherung.R` | Quote und Schadenexzedent (2.6) |
| `R/08_cashflows.R` | Zusammenführung, Langformat, CSV-Ausgabe, `run_simulation()` |
| `R/einstieg.R` | reproduzierbarer Einstieg mit festem Seed |

Aufruf:

```sh
Rscript R/einstieg.R          # schreibt ergebnisse/*.csv
Rscript tests/testthat.R      # testthat-Suite
```

## 2.1 Indexierung

- `historic_indices_xmpl` enthält Jahresinflationen `Index_gross` und `Index_re` von 1960 bis
  2023. Daraus werden kumulierte Preisniveaus als Produkt der `(1 + Index)`-Faktoren gebildet und
  auf `parameter$index_year = 2022` normiert (`Transition_factor_gross`, `Transition_factor_re`).
  Für Jahre ab 2024 werden `index_gross_future = 0.03` und `index_re_future = 0.02`
  fortgeschrieben. Die so gebaute Bruttoreihe stimmt mit `indices_xmpl$Transition_factor` überein
  (Test `test-01-indizes.R`).
- Zahlungen und Reserven eines Kalenderjahres `t` werden in Preise des festen Indexjahres
  umgerechnet: `indexiert = nominal / Transition_factor_gross[t]`. Rückgerechnet wird mit
  `nominal = indexiert * Transition_factor_gross[t]`.
- Entsprechend der Empfehlung der UAG (2.1) wird derselbe Index auch für die Reserven verwendet
  und ein über die Reservierungsjahre konstantes Indexjahr (2022) genutzt.
- `indices_xmpl` wird nicht als Recheninput verwendet, sondern nur als Kontrollgröße im Test.

## 2.2 Trennung von Basis- und Großschäden

- Ein Schaden wird als Großschaden eingestuft, wenn sein **indexierter Schadenaufwand** zu
  irgendeinem Jahresende mindestens `threshold = 400.000` erreicht. Als Schadenaufwand wird die
  Summe aus kumulierten Zahlungen (`Cl_payment_cal + An_payment_cal`) und der Reserve am
  Jahresende (`Cl_reserve + An_reserve`) verwendet, jeweils indexiert. Ein einmaliger
  Überschreiter bleibt dauerhaft Großschaden (2.2).
- Das Jahr des Großwerdens `t0` ist das erste Kalenderjahr, in dem die Schwelle erreicht wird.
  Ab `t0` beginnt die Zählung der Abwicklungsjahre seit Großwerden neu mit Abwicklungsjahr 1
  (2.4.1).
- Trennung nach **Methode 3** (2.2): Zahlungen vor `t0` verbleiben im Zahlungsdreieck der
  Basisschäden; die Zahlung im Jahr `t0` und alle späteren Zahlungen (auch negative) gehören zum
  Großschaden. Die gesamte HGB-Reserve wird ab dem Jahresende `t0` dem Großschaden zugerechnet.
  Die UAG-Standardvariante „Zahlung im Jahr des Großwerdens gehört zum Großschaden“ ist damit
  umgesetzt; die im Bericht erwähnte Abweichung des Papers (Zahlung noch zu Basis) ist nicht
  verwendet.
- **Sonderschäden** (2.5): Im Beispiellauf sind `lower_outlier_limit = -Inf` und
  `upper_outlier_limit = Inf`, und die Daten enthalten kein manuelles Sonderschaden-Flag. Nach
  der Berichtssystematik sind Sonderschäden nur mit Reserviererwissen bzw. manueller Kennzeichnung
  identifizierbar; daher enthält der Beispiellauf keine Sonderschäden. Der Code unterstützt
  optional `parameter$special_claim_ids` oder eine endliche obere Ausreißergrenze auf die
  indexierte Reserve am Bewertungsstichtag. Solche Sonderschäden werden nicht gesampelt, sondern
  deterministisch mit ihrer aktuellen indexierten Reserve im Folgejahr abgewickelt (eine
  Vereinfachung, weil ohne Einzelfallabschätzung kein Auszahlungsmuster vorliegt).

## 2.3 Basisschäden

- **Datenraster**: Die Rohdaten enthalten je Schaden nur Jahre mit Aktivität (Zahlung oder
  Reserveänderung). Für Pools und Reserveklassen wird je Schaden ein vollständiges Jahresraster
  gebildet: fehlende Jahre erhalten Zahlung 0 und die zuletzt bekannte Reserve; offene Schäden
  werden bis zum Bewertungsjahr 2023 fortgeschrieben, bei denen die Reserve am Ende 0 ist, endet
  das Raster mit dem letzten beobachteten Jahr.
- **Schadenanteil (2.3.1)**: Für die Basisschäden wird ein Zahlungsdreieck der indexierten
  `Cl_payment_cal` über Anfalljahr und Abwicklungsjahr (seit Anfall) gebildet, inklusive der
  Basis-Zahlungen späterer Großschäden vor ihrem `t0`. Die Abwicklungsfaktoren werden
  volumen gewichtet als Summe der kumulierten Zahlungen im Folgejahr / Summe im Vorjahr geschätzt;
  bei nicht positivem Nenner/Zähler gibt es einen Fallback auf den Mittelwert positiver
  Einzelverhältnisse bzw. 1. Projektion bis zum maximal beobachteten Abwicklungsjahr (35); danach
  Faktor 1. Die zukünftigen indexierten Increments werden in nominale Zahlungen des jeweiligen
  Kalenderjahres umgerechnet.
- **Bekannt/unbekannt im Basisschaden**: Die gesamte zukünftige Basis-Schadenzahlung eines
  Anfalljahres wird in den bekannten und unbekannten Teil aufgeteilt. Der bekannte Anteil ist
  höchstens die Summe der Basis-Schadenreserven am Bewertungsstichtag (`cl_reserve_2023`); der
  Rest ist unbekannt (IBNR). Formal: `known = 0` falls Reserve `<= 0` oder Prognose `<= 0`, sonst
  `min(Reserve, Prognose)`; `unknown = Prognose - known`. Im Beispiellauf übersteigen die
  HGB-Basisreserven die Chain-Ladder-Fortschreibung in allen Anfalljahren, weshalb der Basis-
  Schaden-IBNR hier 0 ist. Das ist eine Folge der gewählten paid-only-Projektion und der
  Sicherheitspuffer in den HGB-Reserven, nicht ein fehlender Rechenschritt.
- **Bekannte Basis-Renten (2.3.2 / 2.4.6)**: Aktive Renten aus `active_annuities_xmpl`, deren
  Schaden kein Großschaden ist, werden deterministisch mit den Überlebenswahrscheinlichkeiten der
  Sterbetafel abgewickelt (Multiplikation der vereinbarten Zahlungen mit der
  Überlebenswahrscheinlichkeit). Das Geschlecht `w` wird auf die weibliche Tafel `f` abgebildet.
  Das Alter im Jahr `t` ist `t - Birth_year + Age_shift(Gender, Birth_year)`; die Verschiebung
  wird aus `age_shift_xmpl` gelesen (Klemmung auf den Tabellenbereich). Die Rente läuft bis
  `Annuity_end` (falls `> 0`) bzw. bis zum Mortalitätsende (Wahrscheinlichkeit 1 bei Alter 121).
  `Dynamic` wird als jährliche Steigerung `(1 + Dynamic)^(Jahr - Annuity_start)` berücksichtigt
  (in den Beispieldaten 0).
- **Unbekannte Basis-Renten (2.3.2)**: Die zukünftigen Rentenanerkennungen werden additiv aus den
  historischen Anerkennungen in `pool_of_annuities_xmpl` (nur Basis-Schäden) und der
  `exposure_xmpl` geschätzt: Für jedes Abwicklungsjahr seit Anfall wird die Anerkennungsrate je
  Exposure-Einheit aus den Anerkennungen im Fenster `years_for_ibnr_pools = 2014:2023` gebildet
  und mit der Exposure der Anfalljahre multipliziert. Für die Durchschnittsrente werden je
  Geschlecht der indexierte Mittelwert der Jahreszahlung, die durchschnittliche Verzögerung bis
  `Annuity_start`, das durchschnittliche Alter bei Anerkennung, die durchschnittliche Dauer und
  die durchschnittliche Dynamik gebildet, daraus ein fiktiver Rentencashflow je Mann und Frau
  berechnet und die beiden Cashflows gleichgewichtet gemittelt (2.3.2). Die erwarteten
  Anzahlen werden hier deterministisch als Bruchzahlen mit dem Durchschnitts-Cashflow
  multipliziert.

## 2.4 Großschäden

### 2.4.1/2.4.2 Abwicklungsjahre und Reserveklassen

- Abwicklungsjahr seit Großwerden: `Calendar_year - t0 + 1`.
- Die Reserveklasse ergibt sich aus der indexierten HGB-Gesamtreserve (`Cl_reserve + An_reserve`)
  am Jahresende über `findInterval(reserve, reserve_classes) + 1`. Mit
  `reserve_classes = c(1, 200001, 400001, 700001, 1400001)` entstehen sechs Klassen:
  Klasse 1 für Reserve `< 1` (insbesondere 0), Klasse 2 `[1, 200001)`, Klasse 3
  `[200001, 400001)`, Klasse 4 `[400001, 700001)`, Klasse 5 `[700001, 1400001)` und Klasse 6
  `>= 1400001`. Diese offene oberste Klasse deckt die hohen Reserven ab; die Grenzen werden
  nicht zusätzlich indexiert, weil alle Reserven bereits auf das feste Indexjahr 2022 indexiert
  sind.

### 2.4.3 Pools

- Für jeden historischen Großschaden werden aus dem vollständigen Jahresraster Transitionen
  `y -> y+1` gebildet, solange `y >= t0` und das Zahlungsjahr `y+1` in `years_for_pools =
  2014:2023` liegt. Die Zahlungsjahre werden hier als **Stichjahre/Kalenderjahre** interpretiert
  („Historie der letzten Stichjahre“ im Bericht), nicht als Anfalljahre; nur so entstehen auch
  für hohe Abwicklungsjahre volle Pools aus älteren Anfalljahren.
- Eine Poolzeile enthält: Abwicklungsjahr `i` (Zustand am Ende von `y`), Reserveklasse `rk`
  (am Ende von `y`), die indexierte Zahlung im Folgejahr `y+1` und die neue Reserveklasse
  `rk_next` (am Ende von `y+1`). Zusätzlich wird vermerkt, ob im Folgejahr eine neue Rente
  anerkannt wurde (siehe 2.4.7).
- **Zahlungskomponente**: Da Schäden und Renten im Bericht (2.3.2, 2.4.6, 2.4.7) getrennt
  behandelt werden, speichert die Poolzahlung die `Cl_payment_cal` (Schadenzahlung); die
  Rentenzahlungen werden über `active_annuities`, `pool_of_annuities` und die Sterbetafel
  modelliert. Die Reserveklasse verwendet weiterhin die Gesamtreserve einschließlich
  Rentenreserve.
- Die Parameter `lower_outlier_limit` und `upper_outlier_limit` filtern Poolzahlungen, wenn sie
  endlich gesetzt sind (2.4.3); mit `-Inf/Inf` wird nichts ausgeschlossen, auch negative
  Zahlungen (Regresse) bleiben im Pool.
- Pools sind nach `(Abwicklungsjahr, Reserveklasse)` geschlüsselt. Für sehr dünn besetzte Pools
  (insbesondere Klasse 1 mit Reserve 0) gelten transparente Fallbacks: exakter Pool; bei
  Klasse 1 alle Klasse-1-Beobachtungen über die Abwicklungsjahre, sonst keine Zahlung; bei
  anderen Klassen die nächstliegende Reserveklasse desselben Abwicklungsjahres; im Nachlauf die
  nächstliegende Klasse bzw. alle Nachlaufbeobachtungen.

### 2.4.4 Nachlauf

- `start_of_tail = 17` wird als `M + 1` gelesen, also `M = 16`; `end_of_tail = 50` ist `T`.
- Für Zustände mit Abwicklungsjahr `i < M` wird aus dem regulären Pool `P_{i,rk}` gezogen.
  Sobald der Zustand `i >= M` ist, wird der Nachlaufpool der Reserveklasse genutzt. Historische
  Zahlungen im Nachlauf (Zahlungs-Abwicklungsjahr `d = i + 1 >= M + 1`) werden mit
  `j = d - M` auf den Stand `M+1` hochskaliert:
  `Z_{M+1} = Z_{M+j} * (T-M) / (T-M-j+1)`.
- Beim Sampling wird daraus für die Zahlung im Abwicklungsjahr `d = i + 1` wieder
  `Z_d = Z_{M+1} * (T-M-j+1)/(T-M)` mit `j = d-M`; für `d = M+1` ist der Faktor 1, für
  `d = T` ist er `1/(T-M)`, danach wird keine Zahlung mehr erzeugt. Die Reserveklassenwechsel
  sind im Nachlaufpool wie im Bericht enthalten. Die Tests prüfen die Skalierung explizit
  (`test-05-grossschaeden.R`).

### 2.4.5 Spätgroßschäden

- Historische Großschäden mit Großwerden `t0` im Fenster `years_for_ibnr_pools = 2014:2023`
  werden nach ihrem Abwicklungsjahr seit Anfall `n = t0 - Origin_year + 1` gruppiert. Für jedes
  `n` wird die Ereignisrate je Exposure-Einheit gebildet: Anzahl Ereignisse / Summe Exposure der
  Anfalljahre, die im Fenster `2014:2023` ein Ereignis im Abwicklungsjahr `n` erzeugen konnten.
  Für jedes zukünftige Kalenderjahr `t0 = Origin_year + n - 1 > 2023` ist der Erwartungswert
  `mu = Rate_n * Exposure[Origin_year]`.
- Die Anzahl wird stochastisch als `Poisson(mu)` gezogen (der Bericht erlaubt ausdrücklich eine
  stochastische Erweiterung des deterministischen additiven Ansatzes). Die Schadengröße wird aus
  historischen Spätgroßschäden gezogen, die im selben Abwicklungsjahr `n` groß geworden sind
  (Donor-Pool); bei fehlenden Donoren wird `expected_year_of_growing_large = 3` bzw. das nächste
  vorhandene Abwicklungsjahr genutzt. Vom Donor werden die indexierte Zahlung im Jahr des
  Großwerdens und die Reserveklasse am Ende dieses Jahres übernommen; die weitere Entwicklung
  läuft über denselben Pool-Sampler wie bei bekannten Großschäden. Alle Zahlungen dieser Schäden
  erscheinen als `unbekannt`, Segment `Groß`; Zahlungen vor dem Großwerden sind gemäß Methode 3
  im Basis-Dreieck enthalten.

### 2.4.6 Anerkannte Renten

- Aktive Renten aus `active_annuities_xmpl` werden je Simulation mit einem zufälligen Todesjahr
  abgewickelt: Die jährliche Sterbewahrscheinlichkeit wird aus `mortality_xmpl` zum Alter
  `Kalenderjahr - Birth_year + Age_shift` und Geschlecht gelesen; `w` wird auf `f` abgebildet,
  Alterswerte werden auf den Tabellenbereich geklemmt. Ab dem Jahr nach dem Bewertungsstichtag wird
  gezogen, in welchem Jahr die Person stirbt (kumulierte Sterbewahrscheinlichkeit); die
  vereinbarte Zahlung wird bis einschließlich Todesjahr in voller Höhe gezahlt und danach auf 0
  gesetzt. Bei aufgeschobenen Renten (`Annuity_start > Bewertungsjahr`) wird erst ab
  `Annuity_start` gezahlt, sofern die Person dann noch lebt. Für bekannte Großschäden ist diese
  Abwicklung stochastisch (2.4.6), für Basisschäden deterministisch über
  Überlebenswahrscheinlichkeiten (2.3.2).

### 2.4.7 Zukünftige Verrentungen

- `pool_of_annuities_xmpl` enthält die historischen Rentenanerkennungen mit
  Erkennungsjahr (`Entering_year`), Start-/Endjahr, Geburtsjahr, Geschlecht, Jahreszahlung und
  Dynamik. Für jede Großschaden-Transition wird geprüft, ob für den Schaden im Folgejahr eine
  Anerkennung vorliegt; ist das der Fall, trägt die Poolzeile diese Information.
- Wird eine solche Poolzeile beim Sampling gezogen, entsteht eine neue Rente mit denselben
  Charakteristiken, verschoben auf das zukünftige Anerkennungsjahr: Das Alter bei Anerkennung
  bleibt erhalten (neues Geburtsjahr = neues Anerkennungsjahr - altes Alter), Verzögerung bis
  `Annuity_start` und Dauer (`Annuity_end - Annuity_start`) bleiben erhalten, die Zahlung wird
  vom historischen Anerkennungsjahr auf das zukünftige Zahlungsjahr indexiert. Die neue Rente
  wird anschließend wie eine anerkannte Rente stochastisch über die Sterbetafel abgewickelt
  (2.4.7). Die Zahlungen erscheinen als `Rente` beim jeweiligen Schaden (bekannt bzw. unbekannt).
- **Datenbeobachtung**: In den bereitgestellten synthetischen Beispieldaten stimmen die
  Beträge in `active_annuities`/`pool_of_annuities` nicht exakt mit `An_payment_cal`/
  `An_reserve` in `claims_data` überein. Die Implementierung nutzt daher die
  Renten-Charakteristiken für die Renten-Cashflows und die `Cl_*`-Spalten für die
  Schaden-Cashflows; die Gesamtreserve (`Cl_reserve + An_reserve`) dient weiterhin der
  Reserveklassenzuordnung. Diese Entscheidung ist eine Folge der Datenlage und in der
  Ergebnisinterpretation zu beachten.

## 2.6 Rückversicherung

Der Bericht beschreibt Quote und anschließenden Schadenexzedent pro Risiko mit Indexklausel,
definiert aber die Vertragsfelder `Margin_type`/`Margin` nicht näher. Umgesetzt ist folgende,
transparente Auslegung:

- Je Anfalljahr gilt der Vertrag aus `reinsurance_xmpl` (`Quota_share`, `Priority`, `Limit`,
  `Base_year`, `Margin`, `Margin_type`).
- Die Quote zediert `Quota_share * Bruttozahlung` jeder Zahlung.
- Der Schadenexzedent je Risiko wird auf den nach Quote verbleibenden Anteil
  `(1 - Quota_share) * kumulierte Bruttozahlung` angewendet. Priorität und Limit werden mit dem
  RV-Index (`Index_re`, künftig 2 %) vom `Base_year` auf das Zahlungsjahr indexiert; `Margin`
  erhöht die Priorität um `(1 + Margin)` (bei `Margin_type = none` ist `Margin = 0`). Die
  `Margin_type`-Bezeichnung wird nur mitgeführt, nicht weiter interpretiert, weil der Bericht
  dazu keine Definition enthält.
- Der XL-Anteil eines Jahres ist die positive Differenz zwischen gedecktem kumuliertem Excess
  im Zahlungsjahr und der bisherigen kumulierten XL-Zahlung; eine einmal gezahlte Entlastung
  wird nicht zurückgefordert. Die XL-Zahlung wird proportional auf Schaden- und
  Rentenkomponenten desselben Schadensjahres verteilt.
- Die Historie bis zum Bewertungsjahr wird in der kumulierten XL-Rechnung mitgeführt:
  `build_reinsurance_history()` stellt die historischen Zahlungen (`Cl_payment_cal +
  An_payment_cal`) aller Groß- und Sonderschäden bis einschließlich 2023 als Ledgerzeilen mit
  derselben Bruttoindexierung wie die Zukunft (`Cl_payment_idx + An_payment_idx`, Indexjahr
  2022) bereit. `apply_reinsurance()` verarbeitet diese Historie vor den zukünftigen Zeilen
  durch dieselbe Schleife je Schaden und filtert erst danach auf Zahlungsjahre > 2023. Damit ist
  der Startwert für `cum_gross` die kumulierte Bruttozahlung bis zum Bewertungsjahr und der
  Startwert für `cum_xl` die bis dahin gewährte XL-Entlastung; Vorzahlungen knapp unter der
  Priorität wirken sich im ersten Folgejahr aus. Die Vor-t0-Zahlungen eines Großschadens zählen
  mit, weil die Rückversicherung auf den vollständigen Cashflow je Risiko abstellt (2.6.1).
- Für Basisschäden wird kein Einzel-XL modelliert, weil die Großschadengrenze (400.000)
  unterhalb der kleinsten Priorität (500.000 in 1989–1993) liegt und Basisschäden nicht
  einzelschadenweise fortgeschrieben werden (2.2). Basisschäden erhalten nur die Quote.
- `cashflows_brutto.csv` enthält die Bruttosicht; `cashflows_zediert.csv` und
  `cashflows_netto.csv` werden bei `use_reinsurance = TRUE` zusätzlich geschrieben
  (`netto = brutto - zediert`).

## Ausgabeformat und Annahmen

- Bewertungsstichtag ist das Kalenderjahr 2023 (Ende der Daten). Ausgegeben werden ausschließlich
  **zukünftige** Zahlungen mit `Kalenderjahr der Zahlung > 2023` und Anfalljahren
  1989–2023. Die Beträge sind Nominalbeträge des Zahlungsjahres (indexierter Betrag ×
  Brutto-Übergangsfaktor des Zahlungsjahres), in Euro.
- Langformat-Spalten:
  - `Anfalljahr`: Anfalljahr (`Origin_year`)
  - `Kalenderjahr_der_Zahlung`: Zahlungskalenderjahr
  - `bekannt_unbekannt`: `bekannt` (gemeldete Schäden einschließlich bekannter Renten) oder
    `unbekannt` (IBNR: Spätgroßschäden, künftige Rentenanerkennungen, Basis-IBNR)
  - `Schaden_Rente`: `Schaden` oder `Rente`
  - `Segment`: `Basis`, `Groß` oder `Sonder`
  - `Betrag`: Betrag in Euro, auf 2 Nachkommastellen gerundet
- `ergebnisse/cashflows_brutto.csv` ist Pflicht; `cashflows_zediert.csv` und
  `cashflows_netto.csv` kommen wegen `use_reinsurance = TRUE` hinzu; `zusammenfassung.csv`
  fasst die Summen je Sicht, Segment, Bekanntheit und Art zusammen.
- Der Beispiellauf nutzt `n = 1`, `seed = 42` wie in `parameter/parameter.R`. Bei `n = 1` ist
  das Ergebnis ein einzelner reproduzierbarer Simulationspfad und **kein konvergierter Best
  Estimate**. Für `n > 1` rechnet `run_simulation()` `n` unabhängige Pfade: Pfad `p`
  (`1..n`) erhält deterministisch den Seed `seed + p - 1` (also `42, 43, ...` bei `seed = 42`);
  die Pfade sind damit unabhängig von der Ausführungsreihenfolge reproduzierbar. Jede Sicht
  (`brutto`, `zediert`, `netto`) wird über die Vereinigung der Schlüssel aller Pfade gemittelt
  (in einem Pfad fehlende Schlüssel zählen als 0) und auf 2 Nachkommastellen gerundet;
  `zusammenfassung.csv` wird aus den gemittelten Sichten gebildet. `ledger` im Rückgabewert ist
  der Ledger von Pfad 1, `ledgers` enthält alle Pfad-Ledger.

## Weitere bewusste Entscheidungen und Grenzen

- `expected_year_of_growing_large` wird als Fallback-Abwicklungsjahr für die Donor-Auswahl der
  Spätgroßschäden genutzt, wenn kein Donor im beobachteten Abwicklungsjahr existiert.
- Die Sterbetafel- und Altersverschiebungsdaten sind synthetisch; die Altersverschiebung wird
  als Kohorteneffekt (`Alter + Age_shift(Gender, Birth_year)`) umgesetzt.
- Die Basis-Renten-Durchschnittsrente ist eine parametrische Näherung (Mittelwerte je
  Geschlecht, gleichgewichtete Mittelung Mann/Frau); sie ist bewusst deterministisch gehalten
  (2.3.2).
- Die Allokation des Basis-Schaden-IBNR über die Restlaufzeit des Chain-Ladder-Cashflows ist
  eine eigene Entscheidung, da der Bericht für Basisschäden keine explizite Aufteilung in
  bekannt/unbekannt vorgibt.
- Nicht umgesetzt sind: manuelle Einzelfallabschätzungen für Sonderschäden (ohne Daten), eine
  feinere Aufteilung von Zahlungen im Jahr des Großwerdens (im Bericht als optionale Variante
  genannt), AAD/AAL und andere Rückversicherungsformen außer Quote + Einzel-XL, sowie die
  Backtesting- und Sensitivitätsrechnungen des Berichts (nicht Teil dieses Auftrags).
- Ein Vergleich mit den Ergebnissen des Auftraggebers ist nicht Teil dieses Auftrags und wurde
  nicht durchgeführt.
