# Gesamtlauf: alle Teile zusammen, Ergebnis im Langformat (Mittel über parameter$n Simulationen).
# Jeder Fluss trägt id (Pfad eines Einzelschadens; NA = ohne Einzelschadenbezug), Claim_id und Gewicht w
# (1/n bei stochastischen Teilen, 1 bei deterministischen), damit Brutto und Rückversicherung dieselben Pfade nutzen.

markiere <- function(cf, status, art, segment, w, claim_id = NULL) {
  if (is.null(cf) || !nrow(cf)) return(NULL)
  if (is.null(cf$id)) cf$id <- NA_character_
  cf$Claim_id <- if (is.null(claim_id)) sub("@[0-9]+$", "", cf$id) else claim_id
  cf$Status <- status; cf$Art <- art; cf$Segment <- segment; cf$w <- w
  cf[, c("Anfalljahr", "Jahr", "Betrag", "id", "Claim_id", "Status", "Art", "Segment", "w")]
}

verdichte <- function(fl, extra = NULL) {
  if (is.null(fl) || !nrow(fl)) return(NULL)
  fl$Betrag <- fl$Betrag * fl$w
  f <- stats::as.formula(paste("Betrag ~", paste(c("Anfalljahr", "Jahr", "Status", "Art", "Segment", extra),
                                                 collapse = " + ")))
  s <- stats::aggregate(f, data = fl, FUN = sum)
  names(s)[names(s) == "Jahr"] <- "Zahlungsjahr"
  s <- s[do.call(order, unname(as.list(s[, c("Segment", "Status", "Art", extra, "Anfalljahr", "Zahlungsjahr")]))), ]
  rownames(s) <- NULL
  s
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
  sim_nr <- function(m) rep(seq_len(n), each = m)

  # bekannte Großschäden, Sonderschäden abgetrennt
  bz <- bekannte_gross_zustaende(d, st, p, bj)
  sonder <- ist_sonderschaden(bz, pi)
  sz <- bz[sonder, ]; gz <- bz[!sonder, ]
  start <- gz[rep(seq_len(nrow(gz)), n), c("Anfalljahr", "i", "k", "y")]
  start$id <- paste0(gz$Claim_id, "@", sim_nr(nrow(gz)))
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
  fl <- list()
  if (isTRUE(p$use_annuities)) {
    rg <- br[seg_r == "Groß", ]
    m <- nrow(rg)
    rg <- rg[rep(seq_len(m), n), ]
    rg$id <- paste0(rg$Claim_id, "@", sim_nr(m))
    rs <- br[seg_r == "Sonder", ]
    rs$id <- rs$Claim_id
    fl$r_gross_bek <- markiere(renten_cashflow(rg, tafel, TRUE), "bekannt", "Rente", "Groß", 1 / n)
    fl$r_gross_neu <- markiere(renten_cashflow(sim$renten, tafel, TRUE), "bekannt", "Rente", "Groß", 1 / n)
    fl$r_spaet <- markiere(renten_cashflow(spaet$renten, tafel, TRUE), "unbekannt", "Rente", "Groß", 1 / n,
                           NA_character_)
    fl$r_sonder <- markiere(renten_cashflow(rs, tafel, FALSE), "bekannt", "Rente", "Sonder", 1)
    fl$r_basis_bek <- markiere(renten_cashflow(br[seg_r == "Basis", ], tafel, FALSE), "bekannt", "Rente", "Basis", 1,
                               NA_character_)
    fl$r_basis_unb <- markiere(basis_renten_zukunft(ein$pool_of_annuities_xmpl, st, ein$exposure_xmpl, p, tf, tafel,
                                                    bj), "unbekannt", "Rente", "Basis", 1, NA_character_)
  }
  fl$s_gross_bek <- markiere(sim$zahlungen, "bekannt", "Schaden", "Groß", 1 / n)
  fl$s_spaet <- markiere(spaet$zahlungen, "unbekannt", "Schaden", "Groß", 1 / n, NA_character_)
  if (nrow(sz)) fl$s_sonder <- markiere(sonder_cashflow(sz, pi), "bekannt", "Schaden", "Sonder", 1)
  dr <- basis_dreiecke(d, st, p, bj)
  bs <- basis_schaden_cashflow(dr, ein$exposure_xmpl, tf, bj)
  fl$s_basis_bek <- markiere(bs$bekannt, "bekannt", "Schaden", "Basis", 1, NA_character_)
  fl$s_basis_unb <- markiere(bs$unbekannt, "unbekannt", "Schaden", "Basis", 1, NA_character_)
  fl <- do.call(rbind, fl)
  rownames(fl) <- NULL
  # Basisflüsse haben keinen Einzelschadenbezug (nur Quote), Basis-Renten bekannter Schäden ebenso (2.3.2).
  fl$id[fl$Segment == "Basis"] <- NA_character_

  rv <- NULL
  if (isTRUE(p$use_reinsurance)) {
    c0 <- ein$claims_data_xmpl
    historie <- data.frame(Claim_id = c0$Claim_id, Jahr = as.integer(c0$Calendar_year),
                           Betrag = c0$Cl_payment_cal + c0$An_payment_cal, stringsAsFactors = FALSE)
    historie <- historie[historie$Claim_id %in% bz$Claim_id, ]
    # Index_re-Niveau; normiert auf das erste Datenjahr, die Klausel nutzt nur Verhältnisse zum Base_year.
    ire <- index_faktoren(ein$historic_indices_xmpl, min(ein$historic_indices_xmpl$Calendar_year),
                          p$index_re_future, spalte = "Index_re")
    rv <- rueckversichere(fl, historie, ein$reinsurance_xmpl, ire, bj)
  }

  list(cashflows = verdichte(fl), fluesse = fl, rv = rv, pools = pi, zustaende = bz, sonder = sz,
       spaet_anzahl = anz, schaeden = st,
       ausgeschlossen_vor_erstem_aj = d[d$Calendar_year == bj & d$Origin_year < p$first_orig_year, ])
}

# Zedierte Beträge je Vertrag und Netto (Brutto - Quote - XL) im Langformat, Spalte Sicht.
rv_ergebnis <- function(erg) {
  if (is.null(erg$rv)) return(NULL)
  zed <- verdichte(erg$rv, "Vertrag")
  netto <- erg$cashflows
  key <- function(x) paste(x$Anfalljahr, x$Zahlungsjahr, x$Status, x$Art, x$Segment)
  ab <- tapply(zed$Betrag, key(zed), sum)
  netto$Betrag <- netto$Betrag - ifelse(is.na(ab[key(netto)]), 0, ab[key(netto)])
  netto$Sicht <- "netto"
  zed$Sicht <- paste0("zediert_", zed$Vertrag)
  out <- rbind(zed[, names(netto)], netto)
  rownames(out) <- NULL
  out
}
