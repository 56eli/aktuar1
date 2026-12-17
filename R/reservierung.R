# Gesamtlauf: alle Teile zusammen, Ergebnis im Langformat (Mittel über parameter$n Simulationen).

summiere <- function(cf, status, art, segment, n = 1L) {
  if (is.null(cf) || !nrow(cf)) return(NULL)
  s <- stats::aggregate(Betrag ~ Anfalljahr + Jahr, data = cf, FUN = sum)
  data.frame(Anfalljahr = s$Anfalljahr, Zahlungsjahr = s$Jahr, Status = status, Art = art, Segment = segment,
             Betrag = s$Betrag / n, stringsAsFactors = FALSE)
}

reserviere <- function(ein, schliessen_bei_wegfall = TRUE) {
  p <- ein$parameter
  set.seed(p$seed)
  bj <- p$last_orig_year # Bewertungsjahr = letztes Anfalljahr = letztes Datenjahr
  stopifnot(max(ein$claims_data_xmpl$Calendar_year) == bj)
  tf <- index_faktoren(ein$historic_indices_xmpl, p$index_year, p$index_gross_future)
  d <- bereite_schaeden(ein$claims_data_xmpl, tf, p$threshold)
  st <- schadenstamm(d, p$expected_year_of_growing_large)
  d <- teile_basis_gross(d, st)
  rp <- if (isTRUE(p$use_annuities)) ein$pool_of_annuities_xmpl else NULL
  rp_leer <- ein$pool_of_annuities_xmpl[0, ]
  obs <- baue_pool_beobachtungen(d, st, p, if (is.null(rp)) rp_leer else rp, schliessen_bei_wegfall)
  pi <- baue_pool_index(obs, p)
  tafel <- sterbetafel(ein$mortality_xmpl, ein$age_shift_xmpl)
  n <- p$n

  # bekannte Großschäden, Sonderschäden abgetrennt
  bz <- bekannte_gross_zustaende(d, st, p, bj)
  sonder <- ist_sonderschaden(bz, pi)
  sz <- bz[sonder, ]; gz <- bz[!sonder, ]
  start <- gz[rep(seq_len(nrow(gz)), n), c("Anfalljahr", "i", "k", "y")]
  sim <- simuliere_pfade(start, pi, tf, rp)

  # Spätgroßschäden
  anz <- spaetgross_anzahl(st, ein$exposure_xmpl, p, bj)
  eintr <- spaetgross_eintritte(d, st, p, if (is.null(rp)) rp_leer else rp)
  anz_n <- anz[rep(seq_len(nrow(anz)), n), ]
  spaet <- simuliere_spaetgross(anz_n, eintr, pi, tf, rp)

  # Renten: bekannte nach Segment ihres Schadens
  aj <- p$first_orig_year:p$last_orig_year
  br <- bekannte_renten(ein$active_annuities_xmpl, bj)
  br <- br[br$Anfalljahr %in% aj, ]
  seg_r <- ifelse(br$Claim_id %in% sz$Claim_id, "Sonder", ifelse(br$Claim_id %in% gz$Claim_id, "Groß", "Basis"))
  out <- list()
  if (isTRUE(p$use_annuities)) {
    rg <- br[seg_r == "Groß", ]
    out$r_gross_bek <- summiere(renten_cashflow(rg[rep(seq_len(nrow(rg)), n), ], tafel, TRUE), "bekannt", "Rente", "Groß", n)
    out$r_gross_neu <- summiere(renten_cashflow(sim$renten, tafel, TRUE), "bekannt", "Rente", "Groß", n)
    out$r_spaet <- summiere(renten_cashflow(spaet$renten, tafel, TRUE), "unbekannt", "Rente", "Groß", n)
    out$r_sonder <- summiere(renten_cashflow(br[seg_r == "Sonder", ], tafel, FALSE), "bekannt", "Rente", "Sonder")
    out$r_basis_bek <- summiere(renten_cashflow(br[seg_r == "Basis", ], tafel, FALSE), "bekannt", "Rente", "Basis")
    out$r_basis_unb <- summiere(basis_renten_zukunft(ein$pool_of_annuities_xmpl, st, ein$exposure_xmpl, p, tf, tafel, bj),
                                "unbekannt", "Rente", "Basis")
  }
  out$s_gross_bek <- summiere(sim$zahlungen, "bekannt", "Schaden", "Groß", n)
  out$s_spaet <- summiere(spaet$zahlungen, "unbekannt", "Schaden", "Groß", n)
  if (nrow(sz)) out$s_sonder <- summiere(sonder_cashflow(sz, pi), "bekannt", "Schaden", "Sonder")
  dr <- basis_dreiecke(d, st, p, bj)
  bs <- basis_schaden_cashflow(dr, ein$exposure_xmpl, tf, bj)
  out$s_basis_bek <- summiere(bs$bekannt, "bekannt", "Schaden", "Basis")
  out$s_basis_unb <- summiere(bs$unbekannt, "unbekannt", "Schaden", "Basis")

  erg <- do.call(rbind, out)
  rownames(erg) <- NULL
  erg <- erg[order(erg$Segment, erg$Status, erg$Art, erg$Anfalljahr, erg$Zahlungsjahr), ]
  list(cashflows = erg, pools = pi, zustaende = bz, sonder = sz, spaet_anzahl = anz, schaeden = st,
       ausgeschlossen_vor_erstem_aj = d[d$Calendar_year == bj & d$Origin_year < p$first_orig_year, ])
}
