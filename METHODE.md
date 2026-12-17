# METHODE – Umsetzung des DAV-Berichts in R (Lauf A, cl1)

Grundlage: DAV-Ergebnisbericht „Stochastische Einzelschadenreservierung“ vom 04.02.2025 (im Folgenden „Bericht“),
Daten `daten/*.rda`, Parameter `parameter/parameter.R`. Nur Base R und `testthat`; `data.table` war nicht nötig.

## Ablauf

`Rscript R/lauf.R` aus dem Wurzelverzeichnis (etwa 4 s auf br1). Ablauf in `R/reservierung.R`, Funktion `reserviere()`:

| Schritt | Bericht | Code |
|---|---|---|
| Daten und Parameter laden | – | `daten.R: lade_eingaben` |
| Indexierung | 2.1 | `daten.R: index_faktoren`, `bereite_schaeden` |
| Trennung Basis/Groß, Jahr des Großwerdens L | 2.2, 3.2.7 | `daten.R: schadenstamm`, `teile_basis_gross` |
| Abwicklungsjahre seit Großwerden | 2.4.1 | `daten.R: teile_basis_gross` (`aj_gross`) |
| Reserveklassen | 2.4.2 | `daten.R: reserveklasse` |
| Pools und Nachlauf | 1.3, 2.4.3, 2.4.4 | `pools.R` |
| Simulation bekannter Großschäden | 2.4 | `gross.R: bekannte_gross_zustaende`, `simuliere_pfade` |
| Spätgroßschäden | 2.4.5 | `gross.R: spaetgross_anzahl`, `spaetgross_eintritte`, `simuliere_spaetgross` |
| Anerkannte Renten | 2.4.6 | `renten.R: bekannte_renten`, `renten_cashflow` |
| Künftige Verrentungen | 2.4.7 | `renten.R: neue_renten` (Rentenzeilen hängen an Pool-Beobachtungen) |
| Basisschäden, Schadenanteil | 2.3.1 | `basis.R: basis_dreiecke`, `basis_schaden_cashflow` |
| Basisschäden, Rentenanteil | 2.3.2 | `renten.R: renten_cashflow` (deterministisch), `basis.R: basis_renten_zukunft` |
| Sonderschäden | 2.5, 2.5.1, 2.5.2 | `sonder.R` |
| Rückversicherung | 2.6, 3.2.1 | `rueckversicherung.R`, `reservierung.R: rv_ergebnis` |
| Ausgabe im Langformat | – | `reservierung.R: markiere`, `verdichte`, `lauf.R` |
| Sensitivitäten | – | `sensitivitaet.R` (eigener Lauf) |

## Ergebnis

`ergebnisse/cashflows_brutto.csv` hat die Spalten Anfalljahr, Zahlungsjahr, Status (bekannt/unbekannt), Art
(Schaden/Rente), Segment (Basis/Groß/Sonder) und Betrag. Die Beträge sind nominal und brutto, nicht diskontiert,
und es sind Mittelwerte über `parameter$n` Simulationen. Gezeigt werden nur Zahlungsjahre nach dem Bewertungsjahr 2023.
`ergebnisse/uebersicht_brutto.csv` summiert über die Jahre. Die Gliederung entspricht dem Vorschlag im Auftrag; der
Bericht legt keine andere nahe.

Der Lauf mit den gegebenen Parametern (n = 1, Seed 42) ergibt in Mio. EUR:

| Segment | Status | Schaden | Rente |
|---|---|---|---|
| Basis | bekannt | 14,15 | 0,37 |
| Basis | unbekannt | 0,62 | 0,43 |
| Groß | bekannt | 81,41 | 10,24 |
| Groß | unbekannt | 22,69 | 0,56 |
| Sonder | bekannt | 30,67 | 1,35 |

Die Summe ist 162,5. Zum Vergleich: Die HGB-Reserven 2023 der Anfalljahre 1989–2023 sind 223,5 (Schaden) und
36,1 (Rente).

**Rückversicherung.** `ergebnisse/cashflows_rv.csv` hat dieselben Spalten und dazu Sicht (zediert_Quote, zediert_XL,
netto); netto = brutto − Quote − XL je Zeile. Summen in Mio. EUR:

| Segment | brutto | zediert Quote | zediert XL | netto |
|---|---|---|---|---|
| Basis | 15,57 | 3,73 | 0,00 | 11,84 |
| Groß | 114,89 | 34,49 | 3,90 | 76,50 |
| Sonder | 32,03 | 12,14 | 14,11 | 5,77 |
| Summe | 162,49 | 50,36 | 18,02 | 94,11 |

**Streuung und Wegfall.** `Rscript R/sensitivitaet.R` (etwa 2,5 min) schreibt `ergebnisse/sensitivitaet.csv`. Über die
Seeds 1–30 bei n = 1 liegt die Summe brutto im Mittel bei 163,82 mit Standardabweichung 6,34, netto bei 93,60 mit
4,50; die Streuung kommt ganz aus dem Segment Groß, Basis und Sonder sind deterministisch. Mit n = 30 (Seed 42) ergibt
sich brutto 163,11 (netto 94,83); werden weggefallene Schäden nicht geschlossen, 189,69 (netto 118,32).

## Entscheidungen

Wo der Bericht eine Frage offenlässt, ist hier festgehalten, wie entschieden wurde (Empfehlung cl1).

### Indexierung (2.1)

Es gibt ein konstantes Indexjahr, `index_year` = 2022. Der Faktor des Jahres t ist das Indexniveau von t geteilt durch
das Niveau von 2022. Die Historie kommt aus `historic_indices_xmpl$Index_gross`, für die Zukunft gelten 3 % p. a.
(`index_gross_future`). Indexiert wird mit nominal / Faktor[Zahlungs- bzw. Stichtagsjahr], und ein künftiger
Nominalwert ist indexiert × Faktor[Jahr].

Geprüft: Die Faktoren stimmen bis auf 2e-13 mit der Spalte `indices_xmpl$Transition_factor` überein (Test
„Indexfaktoren“).

### Großschaden und Jahr des Großwerdens L (2.2)

Der Aufwand eines Jahres ist die Summe aus den kumulierten indexierten Zahlungen (Schaden + Rente) und den indexierten
Reserven (Schaden + Rente) am Jahresende. Ein Schaden ist groß, wenn sein Aufwand in mindestens einem Jahr über
`threshold` = 400 000 liegt. L ist das erste solche Jahr. Ein Schaden, der wieder unter die Schwelle fällt, bleibt
Großschaden.

Für die Aufteilung gilt Methode 3, der UAG-Standard (2.2): Zahlungen vor L gehören zum Basisteil, die Zahlung im Jahr
L und alle späteren zum Großteil.

### Unbekanntes L (3.2.7)

Manche Schäden beginnen in den Daten erst nach ihrem Anfalljahr und sind schon im ersten beobachteten Jahr groß. Für
sie lässt sich L nicht ermitteln. Es wird aus `expected_year_of_growing_large` = 3 geschätzt (Abwicklungsjahr seit
Anfall, 1 = Anfalljahr): L = Anfalljahr + 2, höchstens das erste beobachtete Jahr. Das betrifft 85 Schäden.

Zur Einordnung: Die Großschäden mit voller Historie werden im Mittel im Abwicklungsjahr 2,8 groß (Median 2). Die 85 Schäden mit
geschätztem L gehen in die Pools ein, aber nicht in die Spätgroß-Häufigkeiten und nicht in die Eintrittszustände.

### Abwicklungsjahre (2.4.1)

Gezählt wird seit dem Großwerden: Das Jahr L ist Abwicklungsjahr 1.

### Reserveklassen (2.4.2)

`reserve_classes` sind Untergrenzen der indexierten Schadenreserve: 1, 200 001, 400 001, 700 001 und 1 400 001
ergeben die Klassen 1 bis 5. Eine Reserve unter 1 ist Klasse 0, also „geschlossen“.

Auch geschlossene Großschäden werden weiter simuliert, aus dem Pool der Klasse 0. So können sie wieder aufgehen,
wie es die Pools zeigen. Die Klassen sind fest und nicht vom Abwicklungsjahr abhängig.

### Pools (2.4.3)

Eine Pool-Beobachtung ist ein Übergang eines Großschadens vom Ende des Jahres t−1 zum Ende von t. Der Ausgangszustand
besteht aus dem Abwicklungsjahr i seit Großwerden und der Klasse k. Beobachtet werden die indexierte Schadenzahlung in
t, die neue Klasse und die in t neu anerkannten Renten (2.4.7).

Pool-Regeln:

- Nur Zahlungsjahre t in `years_for_pools` (2014–2023) zählen.
- Die Ausreißergrenzen (`lower/upper_outlier_limit`, hier ±Inf) wirken auf die Zahlung.
- Gezogen wird mit Zurücklegen aus der empirischen Menge, ohne angepasste Verteilung (3.2.9).
- Ein leerer Pool wird durch den nächsten nicht leeren Pool derselben Klasse ersetzt, gemessen am kleinsten Abstand im
  Abwicklungsjahr. Gibt es keinen, gilt die nächste Klasse.
- Es gibt 94 belegte Pools aus 5810 Beobachtungen.

### Lücken und Wegfall (Datenfrage, der Bericht schweigt)

Eine Lücke innerhalb der Historie eines Schadens gilt als fehlende Beobachtung und ergibt keinen Übergang.

1307 Schäden (alle Segmente) verschwinden vor 2023 aus den Daten, obwohl ihre letzte Schadenreserve > 0 war. Ein
Großschaden darunter gilt im Folgejahr als geschlossen, ohne Zahlung (`schliessen_bei_wegfall = TRUE`). Die Regel
wirkt also auf die Pools. Der Basis-Chain-Ladder rechnet nur mit Zahlungen und bleibt davon unberührt. Begründung: Der Bestand 2023 ist dann vollständig, und
ein Schaden, der nicht mehr geliefert wird, hat erkennbar keine Zahlungen mehr.

Sensitivität bei n = 30: Mit `schliessen_bei_wegfall = FALSE` steigt die Summe von 163,1 auf 189,7; die ganze
Änderung liegt im Segment Groß (115,5 auf 142,1, `ergebnisse/sensitivitaet.csv`). Das ist die größte einzelne
Annahme dieses Laufs.

### Nachlauf (2.4.4)

M = `start_of_tail` − 1 = 16, T = `end_of_tail` = 50.

- Zustände mit i ≥ M bilden je Klasse einen gemeinsamen Nachlaufpool.
- Die Zahlung im Abwicklungsjahr M + j wird beim Poolaufbau auf das Niveau M + 1 hochgerechnet, mit dem Faktor
  (T−M−j+1)/(T−M). Beim Ziehen wird sie mit demselben Faktor wieder heruntergerechnet. Die Zahlung fällt also linear
  bis zum Jahr T, wo sie 1/(T−M) beträgt.
- Simuliert wird bis Abwicklungsjahr T.

### Bekannte Großschäden (2.4)

Der Ausgangszustand ist der Zustand am Ende von 2023, für die Anfalljahre 1989–2023. Es gibt 523 bekannte
Großschäden, davon sind 10 Sonderschäden. Jede Simulation zieht je Jahr eine Pool-Zeile aus dem Pool des aktuellen
Zustands.

### Spätgroßschäden (2.4.5), Status „unbekannt“

**Anzahl.** Die Anzahl folgt dem additiven Verfahren mit der Exposure:
λ(a, n) = Exposure_a · Σ Anzahl(n) / Σ Exposure. Dabei ist n das Abwicklungsjahr des Großwerdens seit Anfall, und die
Summen laufen über die Anfalljahre a, in denen n schon beobachtet ist und das Jahr des Großwerdens a + n − 1 in
`years_for_ibnr_pools` liegt, wie bei sicr (Test „Spätgroß-Häufigkeit“). Für alle offenen (a, n) zusammen ist λ = 44,1. Die
ganzzahlige Anzahl je Simulation ist abgerundetes λ plus ein Bernoulli-Wurf mit dem Nachkommaanteil (erwartungstreu,
Test „runde_anzahl“). Über Abwicklungsjahr 35 hinaus gibt es keinen Nachlauf für die Anzahl.

**Eintrittszustand.** Er wird aus bekannten Großschäden der Anfalljahre 1989–2023 mit L in `years_for_ibnr_pools`
gezogen, und zwar mit gleichem
n. Bei weniger als 5 Kandidaten wird das Fenster auf n ± 1, n ± 2 usw. erweitert. Der Eintrittszustand besteht aus der
indexierten Zahlung im Jahr L, der Klasse am Ende von L und den im Jahr L anerkannten Renten. Danach läuft der Schaden
durch die Pools wie ein bekannter Großschaden.

### Renten (2.4.6, 2.4.7, 2.3.2)

**Zahlungsregel.** Die Jahresrente des Jahres t wird gezahlt, wenn t im Zeitraum [Annuity_start, Annuity_end] liegt
(Annuity_end = 0 heißt lebenslang) und der Empfänger zu Beginn von t lebt. Das Sterbejahr wird also noch gezahlt.

**Sterblichkeit.** Das rechnerische Alter ist t − Geburtsjahr + Altersverschiebung. Die Altersverschiebung gilt für
das auf 1910–2023 begrenzte Geburtsjahr, das Alter ist auf −10…121 begrenzt. Der Geschlechtscode „w“ wird als „f“
gelesen.

- Die Werte der Sterbetafel wirken synthetisch (q wächst etwa linear mit dem Alter). Sie werden unverändert
  übernommen.
- `Dynamic` ist in den Daten stets 0. Der Code prüft das (`stopifnot`), eine Dynamik ist nicht umgesetzt.

**Großschäden.** Das Sterbejahr wird je Simulation gezogen, sowohl für anerkannte als auch für neue Renten.

**Neue Renten (2.4.7).** Sie hängen an der gezogenen Pool-Zeile. Übernommen werden das Alter bei Anerkennung, der
Aufschub, die Laufzeit und das Geschlecht. Die Jahresrente wird vom Anerkennungsjahr auf das simulierte Jahr indexiert.

**Basis und Sonder.** Diese Renten werden deterministisch gerechnet, mit Überlebenswahrscheinlichkeiten nach Art der
Lebensversicherung.

**Künftige Basis-Verrentungen (2.3.2), Status „unbekannt“.** Die Anzahl je Exposure und Abwicklungsjahr seit Anfall
wird additiv bestimmt. 36 Basis-Renten im Rentenpool ergeben 11,1 erwartete künftige Anerkennungen.

Gerechnet wird mit einer Durchschnittsrente:

- Jahresrente: indexierter Mittelwert.
- Alter und Aufschub: gerundete Mittelwerte.
- Laufzeit: lebenslang, wenn mindestens die Hälfte der Renten lebenslang war, sonst die mittlere Dauer.
- Geschlecht: Mittel aus Mann und Frau.

### Basisschäden, Schadenanteil (2.3.1)

Das Meldejahr eines Schadens ist sein erstes Datenjahr.

**Bekannt.** Für das Anfalljahr a im aktuellen Abwicklungsjahr k_a wird ein Chain Ladder auf dem indexierten Dreieck
der Basisteile gerechnet. Das Dreieck enthält nur Schäden, die bis k_a gemeldet waren.

**Unbekannt.** Das Verfahren ist additiv: m(r, j) ist die indexierte Zahlung im Abwicklungsjahr j von Schäden mit
Meldung im Abwicklungsjahr r, je Exposure. Für a wird über r > k_a summiert.

Über Abwicklungsjahr 35 hinaus gibt es keinen Basis-Nachlauf.

### Sonderschäden (2.5)

**Identifikation (2.5.1).** Ein bekannter Großschaden ist Sonderschaden, wenn seine indexierte Reserve über jeder
Ausgangsreserve liegt, die in seinem Pool je beobachtet wurde. Das ist der Fall „nie beobachtet“ aus 2.5, mit dem
Maximum als Quantil. Es gibt 10 Sonderschäden.

**Bewertung (2.5.2).** Es gibt keine Einschätzung eines Sachbearbeiters. Deshalb ist die nominale HGB-Reserve der Best
Estimate. Sie wird nach dem erwarteten Muster der Pool-Abwicklung (Markov-Kette über die Klassen) ausgezahlt.
Sonderschaden-Renten sind deterministisch.

### Portfolio-Abgrenzung

Bewertet werden die Anfalljahre 1989–2023 (`first_orig_year` bis `last_orig_year`). Schäden älterer Anfalljahre speisen
nur die Pools. Im Jahr 2023 sind das 127 Schäden mit Zeilen, davon 126 offen, mit zusammen 15,0 Mio. HGB-Reserve. Diese
Schäden sind nicht im Ergebnis.

### Rückversicherung (2.6, 3.2.1)

Der Bericht nennt die Bausteine (Quote, Schadenexzedent je Risiko, Indexklausel), nicht die Formeln
und nicht die Bedeutung der Vertragsfelder in `reinsurance_xmpl`. Entschieden wurde (Empfehlung cl1):

- **Reihenfolge.** Erst die Quote (`Quota_share` jeder Bruttozahlung), dann der Exzedent je Risiko auf den Selbstbehalt
  nach Quote (2.6.1: „Quote und einem anschließenden Schadenexzedenten“).
- **Deckung.** `Limit` ist die Haftstrecke: Deckung `Limit xs Priority` auf die kumulierte Zahlung des Schadens.
- **Indexklausel.** Priorität und Haftstrecke werden mit dem Stabilisierungsfaktor s = Σ z_t / Σ (z_t / g_t)
  multipliziert, g_t = Index_re_t / Index_re_Base_year, künftig mit `index_re_future`. FIC: volle Klausel. SIC:
  Franchise, g_t gilt nur über 1 + `Margin`, sonst 1. APK: Abzugsvariante, max(1, g_t − `Margin`). `none` oder
  Priorität 0: kein Exzedent (Anfalljahre 1994–1998).
- **Was der Exzedent sieht.** Jeden bekannten Großschaden je Simulation mit allen vergangenen Zahlungen aus
  `claims_data_xmpl` (Schaden + Rente, auch vor dem Großwerden) und seinem simulierten Pfad samt Renten. Spätgroßschäden
  nur mit ihrem simulierten Pfad ab L; ihr Basisanteil vor L wird nicht verfolgt (Vereinfachung). Sonderschäden mit dem
  erwarteten Pfad und ihren Renten. Basis nur Quote.
- **Aufteilung.** Die XL-Entlastung eines Jahres wird nach dem Bruttoanteil von Schaden und Rente in diesem Jahr
  aufgeteilt. Ausgegeben werden nur Jahre nach 2023; Entlastungen bis 2023 gelten als abgerechnet.
- **Negative Zahlungen** (Regresse in den Pools) senken die kumulierte Zahlung und damit die Deckung: zwei Zeilen haben
  eine negative XL-Entlastung (zusammen −1 328 EUR).

Das größte XL-Volumen liegt bei den Sonderschäden (14,11 von 17,86), weil ihre Reserven die Priorität weit übersteigen.

### Simulationen

Es gilt `n` = 1 und `seed` = 42 aus den Parametern, mit `set.seed` einmal vor der Simulation. Zwei Läufe ergeben
byte-gleiche CSV-Dateien (sha256 geprüft).

## Offen

- **Lesart der Rückversicherung.** Der Bericht erklärt FIC/SIC/APK und das Feld `Limit` nicht; die Lesart oben (SIC als
  Franchise, APK als Abzug, Limit als Haftstrecke) ist eine Annahme.
- Der Wegfall-Schluss ist die größte Annahme (siehe Sensitivität oben).
- Die Anfalljahre vor 1989 sind ausgeschlossen (15,0 Mio. HGB-Reserve offen).
- Bei n = 1 streut das Ergebnis stark (Standardabweichung 6,3 Mio. auf die Summe).
