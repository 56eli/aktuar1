# Ergebnisse

Erzeugt mit `Rscript R/einstieg.R` (Bewertungsjahr 2023, `n = 1`, `seed = 42`, Nominalbeträge in
Euro). Ausgegeben werden zukünftige Zahlungen mit Kalenderjahr > 2023. Für `n > 1` mittelt
`run_simulation()` die Sichten über `n` deterministisch geseedete Pfade (siehe `../METHODE.md`).

| Datei | Inhalt |
|---|---|
| `cashflows_brutto.csv` | Bruttocashflows im Langformat (Pflichtausgabe) |
| `cashflows_zediert.csv` | zedierte Cashflows (Rückversicherung) |
| `cashflows_netto.csv` | Nettocashflows = brutto − zediert |
| `zusammenfassung.csv` | Summen je Sicht (`brutto`/`zediert`/`netto`), Segment, bekannt/unbekannt, Schaden/Rente |

Spalten des Langformats: `Anfalljahr`, `Kalenderjahr_der_Zahlung`, `bekannt_unbekannt`
(`bekannt`/`unbekannt`), `Schaden_Rente` (`Schaden`/`Rente`), `Segment`
(`Basis`/`Groß`/`Sonder`), `Betrag`. Alle Sichten enthalten dieselbe Schlüsselmenge; Zeilen, deren
Betrag in `zediert` oder `netto` nach Rundung `0.00` ist, werden nicht entfernt und bleiben für
den zeilenweisen Vergleich mit `brutto` erhalten. Details in `../METHODE.md`.
