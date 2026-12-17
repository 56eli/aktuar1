# Pools (Bericht 1.3, 2.4.3) und Nachlauf (2.4.4).
# Ein Pool-Eintrag ist ein beobachteter Übergang eines Großschadens vom Ende des Jahres t-1 (Zustand:
# Abwicklungsjahr seit Großwerden i, Reserveklasse k) zum Ende des Jahres t: indexierte Schadenzahlung im Jahr t,
# neue Reserveklasse, im Jahr t neu anerkannte Renten (2.4.7). Zahlungsjahr t muss in years_for_pools liegen.
# Nachlauf: M = start_of_tail - 1; Zustände i >= M (Zahlung im Abwicklungsjahr M+j, j = i+1-M) bilden je Klasse
# einen Nachlaufpool, die Zahlung wird auf das Niveau M+1 hochskaliert.

nachlauf_faktor <- function(j, M, T) (T - M - j + 1) / (T - M) # Z_{M+j} = Z_{M+1} * faktor

pool_schluessel <- function(i, k, M) ifelse(i < M, paste0(i, "_", k), paste0("N_", k))

baue_pool_beobachtungen <- function(d, st, p, renten_pool, schliessen_bei_wegfall = TRUE) {
  grenzen <- p$reserve_classes
  M <- p$start_of_tail - 1L
  T <- p$end_of_tail
  g <- d[d$gross_teil, ]
  g$kl <- reserveklasse(g$cl_res_i, grenzen)
  n <- nrow(g)
  gleich <- c(g$Claim_id[-1] == g$Claim_id[-n], FALSE)
  folgt <- gleich & c(g$Calendar_year[-1] == g$Calendar_year[-n] + 1L, FALSE)
  v <- which(folgt) # Zeile v = Zustand (t-1), v+1 = Ergebnis (t)
  obs <- data.frame(Claim_id = g$Claim_id[v], jahr = g$Calendar_year[v + 1L], i = g$aj_gross[v], k = g$kl[v],
                    res_i = g$cl_res_i[v], pay_i = g$cl_pay_i[v + 1L], neu_kl = g$kl[v + 1L],
                    stringsAsFactors = FALSE)
  if (schliessen_bei_wegfall) {
    # Ein Schaden, der vor dem letzten Datenjahr aus den Daten verschwindet, gilt im Folgejahr als ohne
    # Zahlung geschlossen (METHODE.md, Entscheidung „Wegfall“).
    letzte <- which(!gleich & g$Calendar_year < max(d$Calendar_year))
    if (length(letzte))
      obs <- rbind(obs, data.frame(Claim_id = g$Claim_id[letzte], jahr = g$Calendar_year[letzte] + 1L,
                                   i = g$aj_gross[letzte], k = g$kl[letzte], res_i = g$cl_res_i[letzte],
                                   pay_i = 0, neu_kl = 0L, stringsAsFactors = FALSE))
  }
  obs <- obs[obs$jahr %in% p$years_for_pools, ]
  obs <- obs[obs$pay_i >= p$lower_outlier_limit & obs$pay_i <= p$upper_outlier_limit, ]
  obs <- obs[obs$i + 1L <= T, ]
  j <- obs$i + 1L - M
  obs$pay_pool <- ifelse(obs$i >= M, obs$pay_i / nachlauf_faktor(j, M, T), obs$pay_i)
  obs$schluessel <- pool_schluessel(obs$i, obs$k, M)
  # Renten, die im Zahlungsjahr anerkannt wurden, hängen an der Beobachtung.
  key_r <- paste(renten_pool$Claim_id, renten_pool$Entering_year)
  key_o <- paste(obs$Claim_id, obs$jahr)
  obs$renten <- lapply(key_o, function(x) which(key_r == x))
  rownames(obs) <- NULL
  obs
}

# Zuordnung jedes möglichen Zustands zu einem nicht leeren Pool. Leerer Pool: nächster nicht leerer Pool derselben
# Klasse (kleinster Abstand im Abwicklungsjahr, der Nachlaufpool zählt als Jahr M), sonst die nächste Klasse.
baue_pool_index <- function(obs, p) {
  M <- p$start_of_tail - 1L
  K <- length(p$reserve_classes)
  zust <- expand.grid(i = seq_len(M), k = 0:K)
  zust$schluessel <- pool_schluessel(zust$i, zust$k, M)
  mitglieder <- split(seq_len(nrow(obs)), obs$schluessel)
  belegt <- zust[zust$schluessel %in% names(mitglieder), ]
  if (!nrow(belegt)) stop("alle Pools leer")
  ziel <- vapply(seq_len(nrow(zust)), function(z) {
    if (zust$schluessel[z] %in% names(mitglieder)) return(zust$schluessel[z])
    abstand <- abs(belegt$k - zust$k[z]) * 1000 + abs(belegt$i - zust$i[z])
    belegt$schluessel[which.min(abstand)]
  }, character(1))
  list(M = M, T = p$end_of_tail, K = K, mitglieder = mitglieder,
       ziel = setNames(ziel, zust$schluessel), obs = obs)
}

pool_fuer <- function(pi, i, k) pi$ziel[pool_schluessel(pmin(i, pi$M), k, pi$M)]

# Zieht für jeden Zustand (i, k) eine Pool-Zeile; Rückgabe: Zeilennummern in pi$obs.
ziehe <- function(pi, i, k) {
  sch <- pool_fuer(pi, i, k)
  out <- integer(length(sch))
  for (s in unique(sch)) {
    w <- which(sch == s)
    m <- pi$mitglieder[[s]]
    out[w] <- m[sample.int(length(m), length(w), replace = TRUE)]
  }
  out
}

# Indexierte Zahlung im Abwicklungsjahr i+1 aus einer gezogenen Zeile (Nachlauf: herunterskaliert).
zahlung_aus_zeile <- function(pi, zeile, i) {
  z <- pi$obs$pay_pool[zeile]
  j <- i + 1L - pi$M
  ifelse(i >= pi$M, z * nachlauf_faktor(j, pi$M, pi$T), z)
}
