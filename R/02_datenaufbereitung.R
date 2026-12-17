# Einlesen und Aufbereiten der Eingaben, Trennung Basis/Gross/Sonder
# (Bericht 2.2, 2.4.1, 2.5).

load_parameter <- function(parameter_file = "parameter/parameter.R") {
  env <- new.env(parent = baseenv())
  sys.source(parameter_file, envir = env)
  if (!exists("parameter", envir = env, inherits = FALSE)) {
    stop("parameter nicht in ", parameter_file, " gefunden")
  }
  env$parameter
}

load_inputs <- function(data_dir = "daten",
                        parameter_file = "parameter/parameter.R",
                        parameter = NULL) {
  if (is.null(parameter)) parameter <- load_parameter(parameter_file)
  rd <- function(nm) load_rda_object(file.path(data_dir, paste0(nm, ".rda")), nm)
  list(
    parameter = parameter,
    claims = rd("claims_data_xmpl"),
    historic_indices = rd("historic_indices_xmpl"),
    active_annuities = rd("active_annuities_xmpl"),
    pool_of_annuities = rd("pool_of_annuities_xmpl"),
    mortality = rd("mortality_xmpl"),
    age_shift = rd("age_shift_xmpl"),
    exposure = rd("exposure_xmpl"),
    reinsurance = rd("reinsurance_xmpl")
  )
}

# Die Rohdaten enthalten nur Jahre mit Aktivitaet (Zahlung oder
# Reserveaenderung). Fuer die Pools wird je Schaden ein vollstaendiges
# Jahresraster bis zur Bewertung (offene Schaeden) bzw. bis zum Abschluss
# gebildet; fehlende Jahre erhalten Zahlung 0 und die Vorjahresreserve.
expand_claim_years <- function(claims, valuation_year) {
  if (nrow(claims) == 0L) return(claims)
  sp <- split(claims, claims$Claim_id)
  sp <- sp[order(claim_sort_key(names(sp)), names(sp))]
  out <- vector("list", length(sp))
  for (i in seq_along(sp)) {
    x <- sp[[i]]
    x <- x[order(x$Calendar_year), , drop = FALSE]
    first_year <- as.integer(x$Calendar_year[[1L]])
    last_obs <- as.integer(x$Calendar_year[[nrow(x)]])
    last_pos <- (x$Cl_reserve[nrow(x)] + x$An_reserve[nrow(x)]) > 0
    last_year <- if (last_pos) as.integer(valuation_year) else last_obs
    if (last_year < first_year) last_year <- first_year
    yrs <- seq.int(first_year, last_year)
    pos <- match(yrs, x$Calendar_year)

    n <- length(yrs)
    clp <- anp <- numeric(n)
    clr <- anr <- rep(NA_real_, n)
    ok <- which(!is.na(pos))
    clp[ok] <- x$Cl_payment_cal[pos[ok]]
    anp[ok] <- x$An_payment_cal[pos[ok]]
    clr[ok] <- x$Cl_reserve[pos[ok]]
    anr[ok] <- x$An_reserve[pos[ok]]
    # Erste Zeile ist immer beobachtet; fehlende Jahre tragen die letzte
    # bekannte Reserve fort.
    if (ok[1L] > 1L) {
      clr[seq_len(ok[1L] - 1L)] <- 0
      anr[seq_len(ok[1L] - 1L)] <- 0
    }
    if (n >= 2L) {
      for (k in 2L:n) {
        if (is.na(clr[k])) clr[k] <- clr[k - 1L]
        if (is.na(anr[k])) anr[k] <- anr[k - 1L]
      }
    }
    out[[i]] <- data.frame(
      Claim_id = x$Claim_id[[1L]],
      Origin_year = as.integer(x$Origin_year[[1L]]),
      Calendar_year = as.integer(yrs),
      Cl_payment_cal = clp,
      Cl_reserve = clr,
      An_payment_cal = anp,
      An_reserve = anr,
      stringsAsFactors = FALSE
    )
  }
  res <- do.call(rbind, out)
  rownames(res) <- NULL
  res
}

prepare_claims <- function(claims, indices, parameter) {
  needed <- c("Claim_id", "Origin_year", "Calendar_year",
              "Cl_payment_cal", "Cl_reserve", "An_payment_cal", "An_reserve")
  if (!all(needed %in% names(claims))) {
    stop("claims_data enthaelt nicht alle erwarteten Spalten")
  }
  valuation_year <- as.integer(max(claims$Calendar_year))
  keep <- claims$Origin_year >= parameter$first_orig_year &
    claims$Origin_year <= parameter$last_orig_year
  raw <- claims[keep, needed, drop = FALSE]
  raw$Origin_year <- as.integer(raw$Origin_year)
  raw$Calendar_year <- as.integer(raw$Calendar_year)
  for (nm in c("Cl_payment_cal", "Cl_reserve", "An_payment_cal", "An_reserve")) {
    raw[[nm]] <- as.numeric(raw[[nm]])
  }

  expanded <- expand_claim_years(raw, valuation_year)
  expanded$Claim_id <- as.character(expanded$Claim_id)
  ord <- order(expanded$Origin_year, claim_sort_key(expanded$Claim_id),
               expanded$Claim_id, expanded$Calendar_year)
  expanded <- expanded[ord, , drop = FALSE]
  rownames(expanded) <- NULL

  expanded$Cl_payment_idx <- index_amount(
    expanded$Cl_payment_cal, expanded$Calendar_year, indices)
  expanded$An_payment_idx <- index_amount(
    expanded$An_payment_cal, expanded$Calendar_year, indices)
  expanded$Cl_reserve_idx <- index_amount(
    expanded$Cl_reserve, expanded$Calendar_year, indices)
  expanded$An_reserve_idx <- index_amount(
    expanded$An_reserve, expanded$Calendar_year, indices)
  expanded$reserve_idx <- expanded$Cl_reserve_idx + expanded$An_reserve_idx

  # Indexierter Schadenaufwand = indexierte kumulierte Zahlungen + indexierte
  # Reserve am Jahresende. Ein Schaden wird Grossschaden, sobald dieser Wert
  # mindestens einmal die Grossschadengrenze erreicht.
  expanded$cum_payment_idx <- ave(
    expanded$Cl_payment_idx + expanded$An_payment_idx,
    expanded$Claim_id, FUN = cumsum)
  expanded$incurred_idx <- expanded$cum_payment_idx + expanded$reserve_idx

  sp <- split(seq_len(nrow(expanded)), expanded$Claim_id)
  info_list <- lapply(sp, function(ix) {
    x <- expanded[ix, , drop = FALSE]
    hit <- which(x$incurred_idx >= parameter$threshold)
    t0 <- if (length(hit) > 0L) as.integer(x$Calendar_year[hit[1L]]) else NA_integer_
    last <- x[nrow(x), ]
    open_at_val <- as.integer(last$Calendar_year) == valuation_year
    reserve_at_val <- if (open_at_val) {
      last$Cl_reserve + last$An_reserve
    } else {
      0
    }
    reserve_idx_val <- if (open_at_val) last$reserve_idx else 0
    data.frame(
      Claim_id = x$Claim_id[[1L]],
      Origin_year = as.integer(x$Origin_year[[1L]]),
      first_year = as.integer(x$Calendar_year[[1L]]),
      last_year = as.integer(last$Calendar_year),
      t0 = t0,
      is_large = !is.na(t0),
      max_incurred_idx = max(x$incurred_idx),
      cl_reserve_2023 = if (open_at_val) last$Cl_reserve else 0,
      an_reserve_2023 = if (open_at_val) last$An_reserve else 0,
      reserve_2023 = reserve_at_val,
      indexed_reserve_2023 = reserve_idx_val,
      class_2023 = reserve_class(reserve_idx_val, parameter$reserve_classes),
      stringsAsFactors = FALSE
    )
  })
  info <- do.call(rbind, info_list)
  rownames(info) <- NULL
  info <- info[order(info$Origin_year, claim_sort_key(info$Claim_id),
                     info$Claim_id), , drop = FALSE]
  rownames(info) <- NULL
  info$dev_large_2023 <- ifelse(info$is_large,
                                valuation_year - info$t0 + 1L, NA_integer_)

  # Sonderschäden (Bericht 2.5): im Beispiellauf sind die Ausreissergrenzen
  # unendlich und es liegen keine manuellen Sonderschaden-Kennzeichnungen
  # vor. Optional koennen special_claim_ids oder eine endliche obere Grenze
  # (auf die indexierte Reserve am Bewertungsstichtag) genutzt werden.
  is_sonder <- rep(FALSE, nrow(info))
  if (!is.null(parameter$special_claim_ids)) {
    is_sonder <- info$Claim_id %in% parameter$special_claim_ids
  } else if (is.finite(parameter$upper_outlier_limit)) {
    is_sonder <- info$is_large &
      info$indexed_reserve_2023 > parameter$upper_outlier_limit
  }
  info$is_sonder <- is_sonder
  info$segment <- ifelse(info$is_sonder, "Sonder",
                         ifelse(info$is_large, "Groß", "Basis"))

  list(claims = expanded, info = info, valuation_year = valuation_year)
}

# Zahlungen, die nach Methode 3 (Bericht 2.2) noch den Basisschaeden
# zuzuordnen sind: alle Zahlungen vor dem Jahr des Grosswerdens; die Zahlung
# im Jahr des Grosswerdens selbst gehoert bereits zum Grossschaden.
add_basis_payment_flags <- function(expanded, info) {
  idx <- match(expanded$Claim_id, info$Claim_id)
  seg <- info$segment[idx]
  t0 <- info$t0[idx]
  expanded$Segment_claim <- seg
  expanded$is_basis_payment <- ifelse(
    seg == "Basis", TRUE,
    ifelse(seg == "Groß" & !is.na(t0) & expanded$Calendar_year < t0, TRUE, FALSE))
  expanded
}
