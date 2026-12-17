# Sonderschäden (Bericht 2.5).
# Identifikation (2.5.1, quantilbasierte Grenze, hier das Maximum): Ein bekannter Großschaden ist ein Sonderschaden,
# wenn seine indexierte Reserve über jeder Reserve liegt, die in seinem Pool je als Ausgangszustand beobachtet wurde
# („nie beobachtet“, erster Spiegelstrich in 2.5).
# Bewertung (2.5.2): deterministisch. Ohne Einschätzung eines Sachbearbeiters ist die HGB-Reserve der Best Estimate;
# das Auszahlungsmuster ist der Erwartungswert der Pool-Abwicklung ab seinem Zustand.

ist_sonderschaden <- function(zust, pi) {
  sch <- pool_fuer(pi, zust$i, zust$k)
  max_res <- vapply(pi$mitglieder, function(m) max(pi$obs$res_i[m]), numeric(1))
  zust$res_i > max_res[sch]
}

# Erwartete indexierte Zahlungen je künftigem Jahr für einen Schaden im Zustand (i, k), über die Pool-Übergänge.
erwartete_pool_zahlungen <- function(pi, i, k) {
  K <- pi$K
  vert <- numeric(K + 1L); vert[k + 1L] <- 1
  out <- numeric(0)
  while (i < pi$T) {
    e <- 0; neu <- numeric(K + 1L)
    for (kk in which(vert > 0) - 1L) {
      m <- pi$mitglieder[[pool_fuer(pi, i, kk)]]
      e <- e + vert[kk + 1L] * mean(zahlung_aus_zeile(pi, m, rep(i, length(m))))
      neu <- neu + vert[kk + 1L] * tabulate(pi$obs$neu_kl[m] + 1L, K + 1L) / length(m)
    }
    out <- c(out, e); vert <- neu; i <- i + 1L
  }
  out
}

sonder_cashflow <- function(sz, pi) {
  teile <- lapply(seq_len(nrow(sz)), function(x) {
    e <- erwartete_pool_zahlungen(pi, sz$i[x], sz$k[x])
    muster <- if (sum(e) > 0) e / sum(e) else c(1, rep(0, length(e) - 1L))
    data.frame(Anfalljahr = sz$Anfalljahr[x], Jahr = sz$y[x] + seq_along(e), Betrag = sz$res[x] * muster,
               id = sz$Claim_id[x], stringsAsFactors = FALSE)
  })
  do.call(rbind, teile)
}
