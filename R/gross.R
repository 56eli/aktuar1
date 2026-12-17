# Großschäden: bekannte Großschäden (Bericht 1.3, 2.4) und Spätgroßschäden (2.4.5), stochastisch.

# Simuliert Pfade ab dem Zustand am Ende des Jahres y (Abwicklungsjahr seit Großwerden i, Reserveklasse k).
# Rückgabe: Schadenzahlungen (Anfalljahr, Jahr, Betrag nominal) und neu entstandene Renten (für renten_cashflow).
# start$id (optional) kennzeichnet den Pfad eines Einzelschadens; er wird an Zahlungen und Renten weitergereicht
# (für die Rückversicherung je Schaden und Simulation, 3.2.1).
simuliere_pfade <- function(start, pi, tf, renten_pool) {
  a <- start$Anfalljahr; i <- start$i; k <- start$k; y <- start$y
  id <- if (is.null(start$id)) rep(NA_character_, nrow(start)) else as.character(start$id)
  aktiv <- which(i < pi$T)
  zahl <- list(); neu <- list()
  while (length(aktiv)) {
    zeile <- ziehe(pi, i[aktiv], k[aktiv])
    jahr <- y[aktiv] + 1L
    betrag <- zahlung_aus_zeile(pi, zeile, i[aktiv]) * tf[as.character(jahr)]
    zahl[[length(zahl) + 1L]] <- data.frame(Anfalljahr = a[aktiv], Jahr = jahr, Betrag = unname(betrag),
                                            id = id[aktiv], stringsAsFactors = FALSE)
    r <- pi$obs$renten[zeile]
    hat <- which(lengths(r) > 0)
    if (length(hat) && !is.null(renten_pool)) {
      w <- rep(hat, lengths(r[hat]))
      nr <- neue_renten(renten_pool, unlist(r[hat]), jahr[w], a[aktiv][w], tf)
      nr$id <- id[aktiv][w]
      neu[[length(neu) + 1L]] <- nr
    }
    k[aktiv] <- pi$obs$neu_kl[zeile]
    i[aktiv] <- i[aktiv] + 1L
    y[aktiv] <- jahr
    aktiv <- aktiv[i[aktiv] < pi$T]
  }
  list(zahlungen = do.call(rbind, zahl), renten = do.call(rbind, neu))
}

# Zustand der bekannten Großschäden am Ende des Bewertungsjahres.
bekannte_gross_zustaende <- function(d, st, p, bewertungsjahr) {
  z <- d[d$gross_teil & d$Calendar_year == bewertungsjahr & d$Origin_year >= p$first_orig_year &
           d$Origin_year <= p$last_orig_year, ]
  data.frame(Claim_id = z$Claim_id, Anfalljahr = z$Origin_year, i = z$aj_gross,
             k = reserveklasse(z$cl_res_i, p$reserve_classes), res_i = z$cl_res_i, res = z$Cl_reserve,
             y = bewertungsjahr, stringsAsFactors = FALSE)
}

# Erwartete Anzahl Spätgroßschäden je Anfalljahr a und Abwicklungsjahr n des Großwerdens (additives Verfahren mit
# der Exposure als Bestandsgröße): lambda(a, n) = Exposure_a * Summe Anzahl(n) / Summe Exposure der Anfalljahre,
# in denen n schon beobachtet ist und das Jahr des Großwerdens a + n - 1 in years_for_ibnr_pools liegt (wie sicr).
spaetgross_anzahl <- function(st, exposure, p, bewertungsjahr) {
  aj <- p$first_orig_year:p$last_orig_year
  ex <- setNames(exposure$Exposure, exposure$Origin_year)[as.character(aj)]
  g <- st[!is.na(st$L) & !st$L_geschaetzt & st$oy %in% aj, ]
  n_gross <- g$L - g$oy + 1L
  n_max <- bewertungsjahr - min(aj) + 1L
  rate <- vapply(seq_len(n_max), function(n) {
    beob <- aj[aj + n - 1L <= bewertungsjahr & (aj + n - 1L) %in% p$years_for_ibnr_pools]
    if (!length(beob)) return(0)
    sum(n_gross == n & g$oy %in% beob) / sum(ex[as.character(beob)])
  }, numeric(1))
  out <- expand.grid(Anfalljahr = aj, n = seq_len(n_max))
  out <- out[out$Anfalljahr + out$n - 1L > bewertungsjahr, ]
  out$lambda <- ex[as.character(out$Anfalljahr)] * rate[out$n]
  out[out$lambda > 0, ]
}

# Ganzzahlige Anzahl: abrunden plus Bernoulli(Nachkommaanteil); Erwartungswert bleibt lambda.
runde_anzahl <- function(lambda) {
  b <- floor(lambda)
  as.integer(b + (stats::runif(length(lambda)) < lambda - b))
}

# Eintrittszustände bekannter Großschäden im Jahr des Großwerdens (L in years_for_ibnr_pools): indexierte Zahlung im
# Jahr L, Reserveklasse am Ende von L, im Jahr L anerkannte Renten. Gruppe n = Abwicklungsjahr des Großwerdens.
spaetgross_eintritte <- function(d, st, p, renten_pool) {
  g <- st[!is.na(st$L) & !st$L_geschaetzt & st$L %in% p$years_for_ibnr_pools &
            st$oy %in% p$first_orig_year:p$last_orig_year, ]
  z <- d[match(paste(g$Claim_id, g$L), paste(d$Claim_id, d$Calendar_year)), ]
  key_r <- paste(renten_pool$Claim_id, renten_pool$Entering_year)
  data.frame(Claim_id = g$Claim_id, n = g$L - g$oy + 1L, pay_i = z$cl_pay_i,
             k = reserveklasse(z$cl_res_i, p$reserve_classes),
             renten = I(lapply(paste(g$Claim_id, g$L), function(x) which(key_r == x))), stringsAsFactors = FALSE)
}

# Kandidaten für Gruppe n: genau n, sonst schrittweise n +/- 1, +/- 2, ... bis mindestens min_anzahl Eintritte.
kandidaten_fuer <- function(eintritte, n, min_anzahl = 5L) {
  for (b in 0:100) {
    w <- which(abs(eintritte$n - n) <= b)
    if (length(w) >= min_anzahl || length(w) == nrow(eintritte)) return(w)
  }
}

simuliere_spaetgross <- function(anzahl, eintritte, pi, tf, renten_pool) {
  cnt <- runde_anzahl(anzahl$lambda)
  if (!sum(cnt)) return(list(zahlungen = NULL, renten = NULL))
  w <- rep(seq_len(nrow(anzahl)), cnt)
  a <- anzahl$Anfalljahr[w]; n <- anzahl$n[w]
  e <- vapply(n, function(x) { kk <- kandidaten_fuer(eintritte, x); kk[sample.int(length(kk), 1L)] }, integer(1))
  y0 <- a + n - 1L
  id <- paste0("spaet@", seq_along(a))
  zahl0 <- data.frame(Anfalljahr = a, Jahr = y0, Betrag = unname(eintritte$pay_i[e] * tf[as.character(y0)]), id = id,
                      stringsAsFactors = FALSE)
  r <- eintritte$renten[e]
  hat <- which(lengths(r) > 0)
  neu0 <- NULL
  if (length(hat) && !is.null(renten_pool)) {
    ww <- rep(hat, lengths(r[hat]))
    neu0 <- neue_renten(renten_pool, unlist(r[hat]), y0[ww], a[ww], tf)
    neu0$id <- id[ww]
  }
  weiter <- simuliere_pfade(data.frame(Anfalljahr = a, i = 1L, k = eintritte$k[e], y = y0, id = id,
                                       stringsAsFactors = FALSE), pi, tf, renten_pool)
  list(zahlungen = rbind(zahl0, weiter$zahlungen), renten = rbind(neu0, weiter$renten))
}
