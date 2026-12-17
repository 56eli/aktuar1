# Basisschaeden (Bericht 2.3): deterministische Schadenprojektion per
# Chain-Ladder auf dem Basis-Zahlungsdreieck sowie deterministische bekannte
# Renten und additive Prognose kuenftiger Rentenanerkennungen.

build_basis_triangle <- function(expanded, info, indices, parameter) {
  valuation_year <- as.integer(max(expanded$Calendar_year))
  origins <- seq.int(as.integer(parameter$first_orig_year),
                     as.integer(parameter$last_orig_year))
  D <- max(1L, valuation_year - min(origins) + 1L)

  basis_rows <- expanded[expanded$is_basis_payment, , drop = FALSE]
  inc_obs <- matrix(0, nrow = length(origins), ncol = D,
                    dimnames = list(as.character(origins), as.character(seq_len(D))))
  if (nrow(basis_rows) > 0L) {
    dev <- basis_rows$Calendar_year - basis_rows$Origin_year + 1L
    ok <- dev >= 1L & dev <= D & basis_rows$Origin_year %in% origins
    if (any(ok)) {
      agg <- tapply(basis_rows$Cl_payment_idx[ok],
                    list(basis_rows$Origin_year[ok], dev[ok]), sum)
      rr <- match(as.integer(rownames(agg)), origins)
      cc <- match(as.integer(colnames(agg)), seq_len(D))
      for (i in seq_len(nrow(agg))) {
        for (j in seq_len(ncol(agg))) {
          inc_obs[rr[i], cc[j]] <- inc_obs[rr[i], cc[j]] + agg[i, j]
        }
      }
    }
  }

  cum_obs <- matrix(NA_real_, nrow = length(origins), ncol = D,
                    dimnames = dimnames(inc_obs))
  obs_max_dev <- integer(length(origins))
  for (i in seq_along(origins)) {
    o <- origins[i]
    mdev <- min(D, valuation_year - o + 1L)
    if (mdev < 1L) mdev <- 1L
    obs_max_dev[i] <- mdev
    cum_obs[i, seq_len(mdev)] <- cumsum(inc_obs[i, seq_len(mdev)])
  }

  factors <- rep(1, max(0L, D - 1L))
  if (D >= 2L) {
    for (d in seq_len(D - 1L)) {
      ok <- !is.na(cum_obs[, d]) & !is.na(cum_obs[, d + 1L])
      denom <- sum(cum_obs[ok, d])
      numer <- sum(cum_obs[ok, d + 1L])
      ratio <- if (is.finite(numer) && is.finite(denom) && denom > 0 &&
                   numer > 0) numer / denom else NA_real_
      if (is.na(ratio)) {
        ind <- which(ok & cum_obs[, d] > 0)
        r <- cum_obs[ind, d + 1L] / cum_obs[ind, d]
        r <- r[is.finite(r) & r > 0]
        ratio <- if (length(r) > 0L) mean(r) else 1
      }
      factors[d] <- ratio
    }
  }

  cum_proj <- cum_obs
  inc_proj <- matrix(0, nrow = length(origins), ncol = D,
                     dimnames = dimnames(inc_obs))
  for (i in seq_along(origins)) {
    mdev <- obs_max_dev[i]
    if (mdev < D) {
      for (d in seq.int(mdev + 1L, D)) {
        prev <- cum_proj[i, d - 1L]
        if (is.na(prev)) prev <- 0
        cum_proj[i, d] <- prev * factors[d - 1L]
        inc_proj[i, d] <- cum_proj[i, d] - prev
      }
    }
  }
  list(origin_years = origins, dev_years = seq_len(D),
       increments_obs = inc_obs, cumulative_obs = cum_obs,
       cumulative_proj = cum_proj, increments_proj = inc_proj,
       factors = factors, obs_max_dev = obs_max_dev,
       valuation_year = valuation_year)
}

project_basis_claims <- function(triangle, info, indices, parameter) {
  valuation_year <- triangle$valuation_year
  origins <- triangle$origin_years
  D <- length(triangle$dev_years)
  basis_info <- info[info$segment == "Basis", , drop = FALSE]
  R_o <- tapply(basis_info$cl_reserve_2023, basis_info$Origin_year, sum)
  R_vec <- numeric(length(origins))
  names(R_vec) <- as.character(origins)
  if (length(R_o) > 0L) {
    idx <- match(names(R_o), as.character(origins))
    ok <- !is.na(idx)
    R_vec[idx[ok]] <- as.numeric(R_o[ok])
  }

  rows <- list()
  k <- 0L
  for (i in seq_along(origins)) {
    o <- origins[i]
    mdev <- triangle$obs_max_dev[i]
    if (mdev >= D) next
    devs <- seq.int(mdev + 1L, D)
    incs <- triangle$increments_proj[i, devs]
    if (all(incs == 0)) next
    T_o <- sum(incs)
    R_o_val <- R_vec[i]
    if (R_o_val <= 0) {
      known_o <- 0
    } else if (T_o <= 0) {
      known_o <- 0
    } else if (T_o >= R_o_val) {
      known_o <- R_o_val
    } else {
      known_o <- T_o
    }
    unknown_o <- T_o - known_o
    for (j in seq_along(devs)) {
      d <- devs[j]
      c_year <- as.integer(o + d - 1L)
      if (c_year <= valuation_year) next
      inc <- incs[j]
      if (abs(inc) < 1e-12) next
      if (abs(T_o) > 1e-12) {
        known <- inc * (known_o / T_o)
        unknown <- inc * (unknown_o / T_o)
      } else {
        known <- 0; unknown <- 0
      }
      if (abs(known) >= 1e-12) {
        k <- k + 1L
        rows[[k]] <- data.frame(
          Claim_id = NA_character_, Origin_year = as.integer(o),
          Calendar_year = c_year, bekannt = "bekannt", Art = "Schaden",
          Segment = "Basis", betrag_index = unname(known),
          check.names = FALSE, stringsAsFactors = FALSE)
      }
      if (abs(unknown) >= 1e-12) {
        k <- k + 1L
        rows[[k]] <- data.frame(
          Claim_id = NA_character_, Origin_year = as.integer(o),
          Calendar_year = c_year, bekannt = "unbekannt", Art = "Schaden",
          Segment = "Basis", betrag_index = unname(unknown),
          check.names = FALSE, stringsAsFactors = FALSE)
      }
    }
  }
  if (length(rows) == 0L) {
    return(data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE))
  }
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

active_contracts_segment <- function(active_annuities, info, segment,
                                     valuation_year) {
  ids <- info$Claim_id[info$segment == segment]
  aa <- active_annuities[active_annuities$Claim_id %in% ids, , drop = FALSE]
  aa <- aa[aa$Origin_year >= min(info$Origin_year) &
             aa$Origin_year <= max(info$Origin_year), , drop = FALSE]
  aa
}

simulate_basis_rente_known <- function(active_annuities, info, indices,
                                       mort_obj, parameter) {
  valuation_year <- as.integer(parameter$last_orig_year)
  if (!isTRUE(parameter$use_annuities)) {
    return(data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE))
  }
  aa <- active_contracts_segment(active_annuities, info, "Basis", valuation_year)
  if (nrow(aa) == 0L) {
    return(data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE))
  }
  rows <- list()
  k <- 0L
  for (i in seq_len(nrow(aa))) {
    row <- aa[i, , drop = FALSE]
    contract <- contract_from_active(row, valuation_year)
    flow <- annuity_flow_deterministic(contract, indices, mort_obj,
                                       valuation_year + 1L)
    if (nrow(flow) == 0L) next
    for (j in seq_len(nrow(flow))) {
      k <- k + 1L
      rows[[k]] <- data.frame(
        Claim_id = as.character(row$Claim_id),
        Origin_year = as.integer(row$Origin_year),
        Calendar_year = as.integer(flow$Calendar_year[j]),
        bekannt = "bekannt", Art = "Rente", Segment = "Basis",
        betrag_index = as.numeric(flow$Betrag[j]) /
          transition_factor(indices, flow$Calendar_year[j], "gross"),
        stringsAsFactors = FALSE)
    }
  }
  if (length(rows) == 0L) {
    return(data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE))
  }
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

average_annuity_profile <- function(pool_rows, mort_obj, indices,
                                    max_offset = 125L) {
  if (nrow(pool_rows) == 0L) {
    return(numeric(max_offset + 1L))
  }
  g <- normalize_gender(pool_rows$Gender)
  T_ent <- transition_factor(indices, pool_rows$Entering_year, "gross")
  pay_idx <- as.numeric(pool_rows$Annual_payment) / T_ent
  delay <- pmax(0, pool_rows$Annuity_start - pool_rows$Entering_year)
  age_enter <- pool_rows$Entering_year - pool_rows$Birth_year
  dyn <- as.numeric(pool_rows$Dynamic %||% 0)
  end_year <- as.numeric(pool_rows$Annuity_end)
  dur <- ifelse(end_year > 0,
                end_year - pool_rows$Annuity_start + 1,
                (pool_rows$Birth_year + 121 - pool_rows$Annuity_start + 1))
  dur <- pmax(1, dur)

  profiles <- list()
  for (gg in c("f", "m")) {
    sel <- which(g == gg)
    if (length(sel) == 0L) next
    avg_pay <- mean(pay_idx[sel])
    avg_delay <- round(mean(delay[sel]))
    avg_age_enter <- round(mean(age_enter[sel]))
    avg_dyn <- mean(dyn[sel])
    avg_dur <- round(mean(dur[sel]))
    prof <- numeric(max_offset + 1L)
    for (k in 0:max_offset) {
      if (k < avg_delay) next
      if (k > avg_delay + avg_dur - 1) next
      start_age_year <- k - avg_delay
      # Fiktive Person: Alter bei Anerkennung avg_age_enter, Geburtsjahr so
      # gewaehlt, dass dieses Alter im Anerkennungsjahr t erreicht wird.
      birth_year <- -avg_age_enter
      # Bei verschobenem Anerkennungsjahr t bleibt die Altersstruktur gleich;
      # die Ueberlebenswahrscheinlichkeit wird ueber das Alter ab t berechnet.
      # Wir berechnen sie hier mit Altersdifferenz zum Anerkennungszeitpunkt
      # (t entspricht Jahr 0 in dieser verschobenen Achse).
      q_years <- if (k > 0) seq.int(0L, k - 1L) else integer(0)
      if (length(q_years) == 0L) {
        surv <- 1
      } else {
        ages <- avg_age_enter + q_years
        # Altersverschiebung haengt vom Geburtsjahr ab; ohne absolute
        # Kalenderjahre hier Naeherung mit Schicht 0 (im Beispiellauf 0).
        prob_tab <- if (gg == "f") mort_obj$prob_f else mort_obj$prob_m
        ages_cl <- pmin(pmax(as.integer(ages), mort_obj$min_age),
                        mort_obj$max_age)
        q <- unname(prob_tab[as.character(ages_cl)])
        surv <- prod(1 - q, na.rm = TRUE)
      }
      prof[k + 1L] <- avg_pay * (1 + avg_dyn)^start_age_year * surv
    }
    profiles[[gg]] <- prof
  }
  if (length(profiles) == 0L) return(numeric(max_offset + 1L))
  if (length(profiles) == 1L) return(profiles[[1L]])
  (profiles[["f"]] + profiles[["m"]]) / 2
}

simulate_basis_rente_unknown <- function(pool_of_annuities, info, exposure,
                                         indices, mort_obj, parameter) {
  valuation_year <- as.integer(parameter$last_orig_year)
  empty <- data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE)
  if (!isTRUE(parameter$use_annuities)) return(empty)
  basis_ids <- info$Claim_id[info$segment == "Basis"]
  pa <- pool_of_annuities[pool_of_annuities$Claim_id %in% basis_ids, , drop = FALSE]
  pa <- pa[pa$Origin_year >= parameter$first_orig_year &
             pa$Origin_year <= parameter$last_orig_year, , drop = FALSE]
  if (nrow(pa) == 0L) return(empty)
  profile <- average_annuity_profile(pa, mort_obj, indices)
  max_k <- length(profile) - 1L

  window <- parameter$years_for_ibnr_pools
  pa_win <- pa[pa$Entering_year %in% window, , drop = FALSE]
  expo <- stats::setNames(as.numeric(exposure$Exposure), as.character(exposure$Origin_year))
  get_expo <- function(origins) {
    v <- expo[as.character(origins)]
    v[is.na(v)] <- 0
    unname(v)
  }
  recognition_rate <- list()
  if (nrow(pa_win) > 0L) {
    dev_n <- pa_win$Entering_year - pa_win$Origin_year + 1L
    for (n in sort(unique(dev_n))) {
      events <- sum(dev_n == n)
      o_range <- seq.int(max(parameter$first_orig_year, min(window) - n + 1L),
                         min(parameter$last_orig_year, max(window) - n + 1L))
      if (length(o_range) == 0L) next
      denom <- sum(get_expo(o_range))
      if (denom <= 0) next
      recognition_rate[[as.character(n)]] <- events / denom
    }
  }
  if (length(recognition_rate) == 0L) return(empty)

  origins <- seq.int(parameter$first_orig_year, parameter$last_orig_year)
  rows <- list()
  krow <- 0L
  for (o in origins) {
    eo <- get_expo(o)
    if (eo <= 0) next
    for (n_ch in names(recognition_rate)) {
      n <- as.integer(n_ch)
      t_rec <- as.integer(o + n - 1L)
      if (t_rec <= valuation_year) next
      mu <- recognition_rate[[n_ch]] * eo
      if (mu <= 0) next
      for (k in 0:max_k) {
        if (profile[k + 1L] == 0) next
        c_year <- t_rec + k
        if (c_year <= valuation_year) next
        krow <- krow + 1L
        rows[[krow]] <- data.frame(
          Claim_id = NA_character_, Origin_year = as.integer(o),
          Calendar_year = as.integer(c_year), bekannt = "unbekannt",
          Art = "Rente", Segment = "Basis",
          betrag_index = mu * profile[k + 1L],
          stringsAsFactors = FALSE)
      }
    }
  }
  if (length(rows) == 0L) return(empty)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}
