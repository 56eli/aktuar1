# Rückversicherung (Bericht 2.6.1, 3.2.1): Quote, danach Schadenexzedent je Risiko mit Indexklausel, angewendet auf
# jeden Großschaden in jeder Simulation (Vergangenheit + simulierte Zukunft), Basisschäden nur Quote.
# Der Bericht nennt die Bausteine, nicht ihre Formeln; die Lesart der Vertragsdaten ist eine Entscheidung (METHODE.md):
#  - Quote: Anteil Quota_share jeder Bruttozahlung.
#  - Schadenexzedent auf den Selbstbehalt nach Quote: Deckung Limit xs Priority (Limit = Haftstrecke).
#  - Indexklausel: Priorität und Haftstrecke werden mit dem Stabilisierungsfaktor
#    s = Summe Zahlungen / Summe (Zahlung / g_t) multipliziert, g_t = Indexstand_t / Indexstand_Base_year (Index_re).
#    FIC: volle Klausel, g_t wie berechnet. SIC: Franchise, g_t nur wenn g_t > 1 + Margin, sonst 1.
#    APK: Abzugsvariante, g_t = max(1, g_t - Margin). none oder Priorität 0: kein Exzedent.

rv_indexstand <- function(f, typ, marge) {
  switch(typ,
         FIC = f,
         SIC = ifelse(f > 1 + marge, f, 1),
         APK = pmax(1, f - marge),
         stop("unbekannte Indexklausel: ", typ))
}

# Exzedent-Entlastung je Jahr für einen Schaden. jahr, betrag: Zahlungen nach Quote (nominal), beliebige Reihenfolge.
# vertrag: eine Zeile aus reinsurance_xmpl; ire: Index_re-Faktoren je Jahr (Niveau, beliebig normiert).
xl_entlastung <- function(jahr, betrag, vertrag, ire) {
  z <- tapply(betrag, jahr, sum)
  j <- as.integer(names(z)); z <- as.numeric(z)
  if (vertrag$Margin_type == "none" || vertrag$Priority <= 0) return(setNames(numeric(length(j)), j))
  g <- rv_indexstand(unname(ire[as.character(j)] / ire[as.character(vertrag$Base_year)]),
                     vertrag$Margin_type, vertrag$Margin)
  s <- if (sum(z / g) > 0) sum(z) / sum(z / g) else 1
  kum <- cumsum(z)
  deckung <- pmin(pmax(kum - vertrag$Priority * s, 0), vertrag$Limit * s)
  setNames(diff(c(0, deckung)), j)
}

# fl: künftige Bruttoflüsse (Anfalljahr, Jahr, Betrag, id, Claim_id, Status, Art, Segment, w).
#     id = NA: Flüsse ohne Einzelschadenbezug (Basis), nur Quote.
# historie: vergangene Bruttozahlungen bekannter Schäden (Claim_id, Jahr, Betrag).
# Rückgabe: zedierte Beträge im Langformat mit Vertrag = Quote/XL.
rueckversichere <- function(fl, historie, rv, ire, bewertungsjahr) {
  rv <- rv[match(unique(fl$Anfalljahr), rv$Origin_year), ]
  stopifnot(!anyNA(rv$Origin_year))
  q <- setNames(rv$Quota_share, rv$Origin_year)
  quote <- fl
  quote$Betrag <- fl$Betrag * q[as.character(fl$Anfalljahr)]
  quote$Vertrag <- "Quote"
  einzel <- fl[!is.na(fl$id), ]
  teile <- lapply(split(seq_len(nrow(einzel)), einzel$id), function(w) {
    e <- einzel[w, ]
    a <- e$Anfalljahr[1]; v <- rv[rv$Origin_year == a, ]
    h <- historie[historie$Claim_id == e$Claim_id[1], ]
    jahr <- c(h$Jahr, e$Jahr)
    betrag <- c(h$Betrag, e$Betrag) * (1 - v$Quota_share)
    x <- xl_entlastung(jahr, betrag, v, ire)
    x <- x[as.integer(names(x)) > bewertungsjahr]
    if (!length(x) || all(x == 0)) return(NULL)
    # Aufteilung der Entlastung eines Jahres auf Schaden und Rente nach deren Bruttoanteil in diesem Jahr
    agg <- stats::aggregate(Betrag ~ Jahr + Art, data = e, FUN = sum)
    tot <- tapply(agg$Betrag, agg$Jahr, sum)
    agg$Betrag <- ifelse(tot[as.character(agg$Jahr)] != 0,
                         agg$Betrag / tot[as.character(agg$Jahr)], 0) * x[as.character(agg$Jahr)]
    agg$Betrag[is.na(agg$Betrag)] <- 0
    data.frame(Anfalljahr = a, Jahr = agg$Jahr, Betrag = agg$Betrag, id = e$id[1], Claim_id = e$Claim_id[1],
               Status = e$Status[1], Art = agg$Art, Segment = e$Segment[1], w = e$w[1], Vertrag = "XL",
               stringsAsFactors = FALSE)
  })
  rbind(quote, do.call(rbind, teile))
}
