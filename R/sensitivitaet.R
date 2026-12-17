# Sensitivitäten: Rscript R/sensitivitaet.R (aus dem Wurzelverzeichnis), Laufzeit einige Minuten.
# Schreibt ergebnisse/sensitivitaet.csv im Langformat (Teil, Lauf, n, Seed, Wegfall_schliesst, Segment, Sicht, Betrag):
#  - Teil "seeds": Seeds 1..30 bei n = 1 (Streuung einer einzelnen Simulation);
#  - Teil "wegfall": n = 30, Seed = parameter$seed, weggefallene Schäden geschlossen (Standard) bzw. nicht.
# Segment "Gesamt" ist die Summe der Segmente; Sicht brutto, netto (netto nur bei use_reinsurance).
for (f in c("daten.R", "pools.R", "renten.R", "gross.R", "basis.R", "sonder.R", "rueckversicherung.R", "reservierung.R"))
  source(file.path("R", f))

ein <- lade_eingaben(".")

summen <- function(erg) {
  sichten <- list(brutto = erg$cashflows)
  rv <- rv_ergebnis(erg)
  if (!is.null(rv)) sichten$netto <- rv[rv$Sicht == "netto", ]
  do.call(rbind, lapply(names(sichten), function(s) {
    x <- sichten[[s]]
    seg <- tapply(x$Betrag, x$Segment, sum)
    data.frame(Segment = c(names(seg), "Gesamt"), Sicht = s, Betrag = c(unname(seg), sum(x$Betrag)),
               stringsAsFactors = FALSE)
  }))
}

lauf <- function(teil, n, seed, wegfall) {
  e <- ein
  e$parameter$n <- n; e$parameter$seed <- seed
  cbind(data.frame(Teil = teil, n = n, Seed = seed, Wegfall_schliesst = wegfall, stringsAsFactors = FALSE),
        summen(reserviere(e, schliessen_bei_wegfall = wegfall)))
}

teile <- c(lapply(1:30, function(s) lauf("seeds", 1L, s, TRUE)),
           list(lauf("wegfall", 30L, ein$parameter$seed, TRUE), lauf("wegfall", 30L, ein$parameter$seed, FALSE)))
out <- do.call(rbind, teile)
out$Betrag <- round(out$Betrag, 2)
dir.create("ergebnisse", showWarnings = FALSE)
write.csv(out, "ergebnisse/sensitivitaet.csv", row.names = FALSE, fileEncoding = "UTF-8")

s <- out[out$Teil == "seeds", ]
print(stats::aggregate(Betrag ~ Sicht + Segment, data = s,
                       FUN = function(b) round(c(Mittel = mean(b), sd = stats::sd(b)) / 1e6, 2)))
print(transform(out[out$Teil == "wegfall" & out$Segment == "Gesamt", c("Wegfall_schliesst", "Sicht", "Betrag")],
                Betrag = round(Betrag / 1e6, 2)))
