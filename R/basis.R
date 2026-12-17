# Basisschäden, deterministisch (Bericht 2.3).
# Schadenanteil (2.3.1): indexierte Zahlungsdreiecke der Basisteile (Methode 3), Chain Ladder.
#  - bekannt: je Anfalljahr a im aktuellen Abwicklungsjahr k_a ein Chain Ladder auf dem Dreieck nur der Schäden,
#    die bis Abwicklungsjahr k_a gemeldet waren (Meldejahr = erstes Datenjahr des Schadens);
#  - unbekannt: additives Verfahren mit der Exposure: m(r, j) = indexierte Zahlungen im Abwicklungsjahr j von
#    Schäden mit Meldung im Abwicklungsjahr r, je Exposure; für a die Summe über r > k_a.
# Rentenanteil (2.3.2): bekannte Renten nach Art der Lebensversicherung, künftige Anerkennungen additiv mal
# Cashflow einer Durchschnittsrente (Mittel aus Mann und Frau).

basis_dreiecke <- function(d, st, p, bewertungsjahr) {
  aj <- p$first_orig_year:p$last_orig_year
  J <- bewertungsjahr - min(aj) + 1L
  b <- d[!d$gross_teil & d$Origin_year %in% aj, ]
  b$r <- st$melde_aj[match(b$Claim_id, st$Claim_id)]
  # P[a, r, j]: indexierte Zahlung im Abwicklungsjahr j von Schäden mit Meldung in r
  P <- array(0, c(length(aj), J, J), dimnames = list(aj, NULL, NULL))
  ai <- match(b$Origin_year, aj)
  for (x in which(b$aj >= 1L & b$aj <= J)) P[ai[x], b$r[x], b$aj[x]] <- P[ai[x], b$r[x], b$aj[x]] + b$cl_pay_i[x]
  beob <- outer(aj, seq_len(J), function(a, j) a + j - 1L <= bewertungsjahr)
  list(aj = aj, J = J, P = P, beob = beob)
}

cl_faktoren <- function(C, beob) {
  J <- ncol(C)
  vapply(seq_len(J - 1L), function(j) {
    w <- beob[, j + 1L]
    n <- sum(C[w, j])
    if (n == 0) 1 else sum(C[w, j + 1L]) / n
  }, numeric(1))
}

basis_schaden_cashflow <- function(dr, exposure, tf, bewertungsjahr) {
  aj <- dr$aj; J <- dr$J
  ex <- setNames(exposure$Exposure, exposure$Origin_year)[as.character(aj)]
  bek <- list(); unb <- list()
  # m(r, j) je Exposure
  m <- matrix(0, J, J)
  for (j in seq_len(J)) {
    w <- dr$beob[, j]
    if (any(w)) m[, j] <- colSums(dr$P[w, , j, drop = FALSE]) / sum(ex[w])
  }
  for (ia in seq_along(aj)) {
    a <- aj[ia]; ka <- bewertungsjahr - a + 1L
    if (ka >= J) next
    inkr <- apply(dr$P[, seq_len(ka), , drop = FALSE], c(1, 3), sum) # nur Schäden mit Meldung bis ka
    C <- t(apply(inkr, 1, cumsum)) * dr$beob
    f <- cl_faktoren(C, dr$beob)
    c_alt <- C[ia, ka]
    js <- (ka + 1L):J
    c_neu <- c_alt * cumprod(f[ka:(J - 1L)])
    zahl_i <- diff(c(c_alt, c_neu))
    jahr <- a + js - 1L
    bek[[ia]] <- data.frame(Anfalljahr = a, Jahr = jahr, Betrag = unname(zahl_i * tf[as.character(jahr)]))
    rs <- (ka + 1L):J
    zu_i <- vapply(js, function(j) sum(m[rs[rs <= j], j]) * ex[ia], numeric(1))
    unb[[ia]] <- data.frame(Anfalljahr = a, Jahr = jahr, Betrag = unname(zu_i * tf[as.character(jahr)]))
  }
  list(bekannt = do.call(rbind, bek), unbekannt = do.call(rbind, unb))
}

# Künftige Rentenanerkennungen bei Basisschäden: Anzahl je Exposure und Abwicklungsjahr seit Anfall, mal
# Durchschnittsrente (Jahresrente: indexierter Mittelwert; Alter bei Anerkennung, Aufschub: Mittelwerte;
# Laufzeit: lebenslang, wenn mindestens die Hälfte lebenslang war, sonst mittlere vereinbarte Dauer).
basis_renten_zukunft <- function(renten_pool, st, exposure, p, tf, tafel, bewertungsjahr) {
  aj <- p$first_orig_year:p$last_orig_year
  L <- st$L[match(renten_pool$Claim_id, st$Claim_id)]
  basis <- (is.na(L) | renten_pool$Entering_year < L) & renten_pool$Origin_year %in% aj
  rp <- renten_pool[basis, ]
  if (!nrow(rp)) return(data.frame(Anfalljahr = integer(), Jahr = integer(), Betrag = numeric()))
  ex <- setNames(exposure$Exposure, exposure$Origin_year)[as.character(aj)]
  J <- bewertungsjahr - min(aj) + 1L
  jr <- rp$Entering_year - rp$Origin_year + 1L
  rate <- vapply(seq_len(J), function(j) {
    beob <- aj[aj + j - 1L <= bewertungsjahr]
    sum(jr == j & rp$Origin_year %in% beob) / sum(ex[as.character(beob)])
  }, numeric(1))
  jahresrente_i <- mean(rp$Annual_payment / tf[as.character(rp$Entering_year)])
  alter <- round(mean(rp$Entering_year - rp$Birth_year))
  aufschub <- round(mean(rp$Annuity_start - rp$Entering_year))
  lebenslang <- mean(rp$Annuity_end == 0) >= 0.5
  tmp <- rp$Annuity_end != 0
  dauer <- if (lebenslang) NA else round(mean(rp$Annuity_end[tmp] - rp$Annuity_start[tmp] + 1))
  out <- list()
  for (a in aj) for (j in seq_len(J)) {
    y <- a + j - 1L
    if (y <= bewertungsjahr || rate[j] == 0) next
    anz <- unname(ex[as.character(a)] * rate[j])
    start <- y + aufschub
    r <- data.frame(Anfalljahr = a, ab = y, start = start, ende = if (lebenslang) 0L else start + dauer - 1L,
                    geburt = y - alter, geschlecht = c("m", "f"),
                    jahresrente = unname(jahresrente_i * tf[as.character(y)]), stringsAsFactors = FALSE)
    cf <- renten_cashflow(r, tafel, stochastisch = FALSE)
    cf$Betrag <- cf$Betrag * anz / 2
    out[[length(out) + 1L]] <- cf
  }
  do.call(rbind, out)
}
