# Einstieg: Rscript R/lauf.R (aus dem Wurzelverzeichnis des Repositorys).
# Schreibt ergebnisse/cashflows_brutto.csv, ergebnisse/uebersicht_brutto.csv und, wenn use_reinsurance,
# ergebnisse/cashflows_rv.csv (zediert je Vertrag und netto).
for (f in c("daten.R", "pools.R", "renten.R", "gross.R", "basis.R", "sonder.R", "rueckversicherung.R", "reservierung.R"))
  source(file.path("R", f))

ein <- lade_eingaben(".")
erg <- reserviere(ein)
cf <- erg$cashflows
cf$Betrag <- round(cf$Betrag, 2)
dir.create("ergebnisse", showWarnings = FALSE)
write.csv(cf, "ergebnisse/cashflows_brutto.csv", row.names = FALSE, fileEncoding = "UTF-8")
rv <- rv_ergebnis(erg)
if (!is.null(rv)) {
  rv$Betrag <- round(rv$Betrag, 2)
  write.csv(rv, "ergebnisse/cashflows_rv.csv", row.names = FALSE, fileEncoding = "UTF-8")
  print(stats::aggregate(Betrag ~ Sicht + Segment, data = rv, FUN = sum))
}
ue <- stats::aggregate(Betrag ~ Segment + Status + Art, data = cf, FUN = sum)
write.csv(ue, "ergebnisse/uebersicht_brutto.csv", row.names = FALSE, fileEncoding = "UTF-8")
print(ue)
cat("Summe:", format(round(sum(cf$Betrag)), big.mark = ".", decimal.mark = ","), "\n")
cat("Sonderschäden:", nrow(erg$sonder), " bekannte Großschäden:", nrow(erg$zustaende), "\n")
