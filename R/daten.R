# Daten laden, indexieren, Schadenhistorie aufbereiten, Basis/Groß trennen (Bericht 2.1, 2.2, 2.4.1).

lade_eingaben <- function(wurzel = ".") {
  e <- new.env()
  for (f in list.files(file.path(wurzel, "daten"), pattern = "\\.rda$", full.names = TRUE)) load(f, envir = e)
  source(file.path(wurzel, "parameter", "parameter.R"), local = e)
  as.list(e)
}

# Überleitungsfaktor je Kalenderjahr auf das Indexjahr (Bericht 2.1: konstantes Indexierungsjahr).
# Historie aus historic_indices_xmpl, Zukunft mit parameter$index_gross_future.
# Indexierter Wert = nominaler Wert / faktor[Jahr]; künftiger Nominalwert = indexierter Wert * faktor[Jahr].
index_faktoren <- function(hist, index_year, future_rate, bis = 2300L, spalte = "Index_gross") {
  jahre <- hist$Calendar_year
  stopifnot(all(diff(jahre) == 1L), index_year %in% jahre)
  zukunft <- seq.int(max(jahre) + 1L, bis)
  jahre_alle <- c(jahre, zukunft)
  rate <- c(hist[[spalte]], rep(future_rate, length(zukunft)))
  # Rate des Jahres t überführt das Niveau t-1 in t.
  stufe <- cumprod(1 + rate) / (1 + rate[1])
  f <- stufe / stufe[jahre_alle == index_year]
  setNames(f, jahre_alle)
}

# Reserveklasse: Untergrenzen aufsteigend; 0 = unter der ersten Grenze (geschlossen).
reserveklasse <- function(reserve_indexiert, grenzen) {
  findInterval(reserve_indexiert, grenzen)
}

# Je Schaden eine lückenlose Zeitreihe? Nein: Lücken bleiben Lücken (fehlende Beobachtung),
# beobachtet wird nur, was eine Zeile hat. Hier: sortieren, indexieren, kumulieren.
bereite_schaeden <- function(claims, tf, threshold) {
  d <- claims[order(claims$Claim_id, claims$Calendar_year), ]
  d$Calendar_year <- as.integer(d$Calendar_year)
  f <- tf[as.character(d$Calendar_year)]
  d$cl_pay_i <- d$Cl_payment_cal / f
  d$an_pay_i <- d$An_payment_cal / f
  d$cl_res_i <- d$Cl_reserve / f
  d$an_res_i <- d$An_reserve / f
  d$paid_cum_i <- ave(d$cl_pay_i + d$an_pay_i, d$Claim_id, FUN = cumsum)
  d$aufwand_i <- d$paid_cum_i + d$cl_res_i + d$an_res_i
  d$ist_gross_jahr <- d$aufwand_i > threshold
  d
}

# Je Schaden: Anfalljahr, erstes/letztes beobachtetes Jahr, Jahr des Großwerdens L (NA = Basisschaden).
# Schäden, deren Historie vor dem ersten Datenjahr beginnt und die im ersten beobachteten Jahr schon groß
# sind, haben ein unbekanntes L (Bericht 3.2.7). Es wird aus parameter$expected_year_of_growing_large geschätzt
# (Abwicklungsjahr seit Anfall, 1 = Anfalljahr): L = Anfalljahr + erwartet - 1, höchstens das erste beobachtete Jahr.
schadenstamm <- function(d, erwartet_aj_gross, erstes_datenjahr = min(d$Calendar_year)) {
  ids <- unique(d$Claim_id)
  idx <- split(seq_len(nrow(d)), factor(d$Claim_id, levels = ids))
  st <- data.frame(
    Claim_id = ids,
    oy = vapply(idx, function(i) d$Origin_year[i[1]], integer(1)),
    erstes = vapply(idx, function(i) d$Calendar_year[i[1]], integer(1)),
    letztes = vapply(idx, function(i) d$Calendar_year[i[length(i)]], integer(1)),
    L = vapply(idx, function(i) {
      g <- which(d$ist_gross_jahr[i])
      if (length(g)) d$Calendar_year[i[g[1]]] else NA_integer_
    }, integer(1)),
    stringsAsFactors = FALSE
  )
  st$voll <- st$oy >= erstes_datenjahr
  unbekannt <- !is.na(st$L) & !st$voll & st$L == st$erstes
  st$L_geschaetzt <- unbekannt
  st$L[unbekannt] <- pmin(st$oy[unbekannt] + as.integer(erwartet_aj_gross) - 1L, st$erstes[unbekannt])
  st$melde_aj <- st$erstes - st$oy + 1L # Abwicklungsjahr (seit Anfall) der ersten Meldung
  rownames(st) <- st$Claim_id
  st
}

# Trennung nach Methode 3 (Bericht 2.2, UAG-Standard): Zahlungen vor L gehören zum Basisteil, alle Zahlungen
# ab L (einschließlich des Jahres L) zum Großteil; die Reserve ab Ende L gehört zum Großteil.
teile_basis_gross <- function(d, st) {
  L <- st$L[match(d$Claim_id, st$Claim_id)]
  d$gross_teil <- !is.na(L) & d$Calendar_year >= L
  d$aj_gross <- ifelse(d$gross_teil, d$Calendar_year - L + 1L, NA_integer_) # Abwicklungsjahr seit Großwerden
  d$aj <- d$Calendar_year - d$Origin_year + 1L # Abwicklungsjahr seit Anfall
  d
}
