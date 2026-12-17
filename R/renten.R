# Renten: anerkannte Renten (Bericht 2.4.6), neue Renten aus den Pools (2.4.7), deterministische Abwicklung
# für Basis- und Sonderschäden (2.3.2, 2.5.2).
# Zahlungsregel: Die Jahresrente des Jahres t wird gezahlt, wenn der Empfänger zu Beginn von t lebt und t im
# vereinbarten Zeitraum [Annuity_start, Annuity_end] liegt (Annuity_end = 0: lebenslang). Das Sterbejahr wird
# also noch voll gezahlt, danach nichts mehr.

geschlecht_tafel <- function(g) ifelse(g %in% c("w", "f"), "f", "m")

sterbetafel <- function(mortality, age_shift) {
  list(
    q = split(setNames(mortality$Probability, mortality$Age), mortality$Gender),
    alter_min = min(mortality$Age), alter_max = max(mortality$Age),
    shift = split(setNames(age_shift$Age_shift, age_shift$Birth_year), age_shift$Gender),
    gj_min = min(age_shift$Birth_year), gj_max = max(age_shift$Birth_year)
  )
}

# Einjährige Sterbewahrscheinlichkeit im Kalenderjahr t (rechnerisches Alter = t - Geburtsjahr + Altersverschiebung).
q_jahr <- function(tafel, geschlecht, geburtsjahr, t) {
  g <- geschlecht_tafel(geschlecht)
  gj <- pmin(pmax(geburtsjahr, tafel$gj_min), tafel$gj_max)
  out <- numeric(length(t))
  for (s in unique(g)) {
    w <- which(g == s)
    alter <- t[w] - geburtsjahr[w] + tafel$shift[[s]][as.character(gj[w])]
    alter <- pmin(pmax(alter, tafel$alter_min), tafel$alter_max)
    out[w] <- tafel$q[[s]][as.character(alter)]
  }
  out
}

# Zufälliges Sterbejahr je Rente; lebend zu Beginn von t0.
ziehe_sterbejahr <- function(tafel, geschlecht, geburtsjahr, t0) {
  n <- length(t0)
  tod <- rep(NA_integer_, n)
  t <- as.integer(t0)
  offen <- seq_len(n)
  while (length(offen)) {
    q <- q_jahr(tafel, geschlecht[offen], geburtsjahr[offen], t[offen])
    stirbt <- stats::runif(length(offen)) < q
    tod[offen[stirbt]] <- t[offen[stirbt]]
    offen <- offen[!stirbt]
    t[offen] <- t[offen] + 1L
  }
  tod
}

# Erwartete Überlebenswahrscheinlichkeit bis Beginn jedes Jahres t0..t1 (deterministisch).
ueberleben <- function(tafel, geschlecht, geburtsjahr, t0, t1) {
  jahre <- t0:t1
  q <- q_jahr(tafel, rep(geschlecht, length(jahre)), rep(geburtsjahr, length(jahre)), jahre)
  setNames(c(1, cumprod(1 - q))[seq_along(jahre)], jahre)
}

# Renten-Cashflow im Langformat (Anfalljahr, Jahr, Betrag) für eine Menge Renten.
# r: data.frame mit Anfalljahr, ab (erstes künftiges Jahr), start, ende (0 = lebenslang), geburt, geschlecht,
# jahresrente (nominal). stochastisch = TRUE: zufälliges Sterbejahr; sonst Erwartungswert.
renten_cashflow <- function(r, tafel, stochastisch, horizont = 2300L) {
  if (!nrow(r)) return(data.frame(Anfalljahr = integer(), Jahr = integer(), Betrag = numeric()))
  ende <- ifelse(r$ende == 0, horizont, r$ende)
  von <- pmax(r$start, r$ab)
  if (stochastisch) {
    tod <- ziehe_sterbejahr(tafel, r$geschlecht, r$geburt, r$ab)
    bis <- pmin(ende, tod)
    n <- pmax(bis - von + 1L, 0L)
    w <- rep(seq_len(nrow(r)), n)
    jahr <- von[w] + sequence(n) - 1L
    out <- data.frame(Anfalljahr = r$Anfalljahr[w], Jahr = jahr, Betrag = r$jahresrente[w])
    if (!is.null(r$id)) out$id <- as.character(r$id[w])
    return(out)
  }
  teile <- lapply(seq_len(nrow(r)), function(x) {
    if (von[x] > ende[x]) return(NULL)
    s <- ueberleben(tafel, r$geschlecht[x], r$geburt[x], r$ab[x], ende[x])
    jahre <- von[x]:ende[x]
    s <- unname(s[as.character(jahre)])
    out <- data.frame(Anfalljahr = r$Anfalljahr[x], Jahr = jahre, Betrag = r$jahresrente[x] * s)
    if (!is.null(r$id)) out$id <- as.character(r$id[x])
    out[s > 0, ]
  })
  do.call(rbind, teile)
}

# Anerkannte Renten zum Bewertungsstichtag als Eingabe für renten_cashflow.
bekannte_renten <- function(active, bewertungsjahr) {
  stopifnot(all(active$Dynamic == 0)) # Dynamik ist in den Daten stets 0; eine Dynamik ist nicht umgesetzt.
  data.frame(Claim_id = active$Claim_id, Anfalljahr = active$Origin_year, ab = bewertungsjahr + 1L,
             start = active$Annuity_start, ende = active$Annuity_end, geburt = active$Birth_year,
             geschlecht = active$Gender, jahresrente = active$Annual_payment, stringsAsFactors = FALSE)
}

# Neue Rente aus einer Zeile von pool_of_annuities, anerkannt im simulierten Jahr y (2.4.7): gleiches Alter und
# Geschlecht bei Anerkennung, gleicher Aufschub und gleiche Laufzeit, Jahresrente vom Anerkennungsjahr auf y indexiert.
neue_renten <- function(rp, zeilen, y, anfalljahr, tf) {
  q <- rp[zeilen, ]
  alter <- q$Entering_year - q$Birth_year
  data.frame(Anfalljahr = anfalljahr, ab = y, start = y + (q$Annuity_start - q$Entering_year),
             ende = ifelse(q$Annuity_end == 0, 0L, y + (q$Annuity_end - q$Entering_year)),
             geburt = y - alter, geschlecht = q$Gender,
             jahresrente = unname(q$Annual_payment * tf[as.character(y)] / tf[as.character(q$Entering_year)]),
             stringsAsFactors = FALSE)
}
