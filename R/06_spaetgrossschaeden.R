# Spaetgrossschaeden / IBNR-Grossschaeden (Bericht 2.4.5): additives
# Anzahlmodell mit Exposure und Sampling der Schaedengroesse aus historischen
# im n-ten Abwicklungsjahr gross gewordenen Schaeden.

build_late_large_model <- function(info, expanded, indices, parameter,
                                   annuity_map, exposure) {
  valuation_year <- as.integer(max(expanded$Calendar_year))
  window <- parameter$years_for_ibnr_pools
  reserve_classes <- parameter$reserve_classes
  ci <- info[info$segment == "Groß" & info$is_large &
               info$t0 %in% window &
               info$Origin_year >= parameter$first_orig_year &
               info$Origin_year <= parameter$last_orig_year, , drop = FALSE]
  if (nrow(ci) == 0L) {
    return(list(rates = numeric(0), donors = list(),
                fallback_dev = as.integer(parameter$expected_year_of_growing_large),
                window = window))
  }
  ci$dev_origin <- as.integer(ci$t0 - ci$Origin_year + 1L)
  exp_vec <- stats::setNames(as.numeric(exposure$Exposure),
                             as.character(exposure$Origin_year))
  get_expo <- function(origins) {
    v <- exp_vec[as.character(origins)]
    v[is.na(v)] <- 0
    unname(v)
  }
  rates <- numeric(0)
  for (n in sort(unique(ci$dev_origin))) {
    events <- sum(ci$dev_origin == n)
    o_range <- seq.int(max(parameter$first_orig_year, min(window) - n + 1L),
                       min(parameter$last_orig_year, max(window) - n + 1L))
    if (length(o_range) == 0L) next
    denom <- sum(get_expo(o_range))
    if (denom <= 0) next
    rates[as.character(n)] <- events / denom
  }

  sp <- split(expanded, expanded$Claim_id)
  donors <- list()
  for (i in seq_len(nrow(ci))) {
    row <- ci[i, , drop = FALSE]
    x <- sp[[row$Claim_id]]
    if (is.null(x)) next
    x <- x[order(x$Calendar_year), , drop = FALSE]
    pos_t0 <- match(row$t0, x$Calendar_year)
    if (is.na(pos_t0)) next
    pay_t0 <- x$Cl_payment_idx[pos_t0]
    class_t0 <- reserve_class(x$reserve_idx[pos_t0], reserve_classes)
    ann_key <- lookup_annuity_key(annuity_map, row$Claim_id, row$t0)
    donor <- data.frame(
      Claim_id = row$Claim_id, dev_origin = row$dev_origin,
      t0 = row$t0, pay_idx = pay_t0, class_t0 = class_t0,
      annuity_key = ann_key, stringsAsFactors = FALSE)
    key <- as.character(row$dev_origin)
    donors[[key]] <- if (is.null(donors[[key]])) donor else rbind(donors[[key]], donor)
  }
  list(rates = rates, donors = donors,
       fallback_dev = as.integer(parameter$expected_year_of_growing_large),
       window = window)
}

pick_donor <- function(late_model, n) {
  keys <- names(late_model$donors)
  if (length(keys) == 0L) return(NULL)
  key <- as.character(n)
  if (!(key %in% keys)) {
    fb <- as.character(late_model$fallback_dev)
    if (fb %in% keys) {
      key <- fb
    } else {
      nums <- as.integer(keys)
      key <- keys[order(abs(nums - n), nums)][1L]
    }
  }
  df <- late_model$donors[[key]]
  if (is.null(df) || nrow(df) == 0L) {
    key <- as.character(late_model$fallback_dev)
    df <- late_model$donors[[key]]
    if (is.null(df) || nrow(df) == 0L) return(NULL)
  }
  df[sample.int(nrow(df), 1L), , drop = FALSE]
}

empty_ledger <- function() {
  data.frame(Claim_id = character(0), Origin_year = integer(0),
             Calendar_year = integer(0), bekannt = character(0),
             Art = character(0), Segment = character(0),
             betrag_index = numeric(0), stringsAsFactors = FALSE)
}

simulate_late_large <- function(info, expanded, indices, parameter, pools,
                                late_model, pool_of_annuities, annuity_map,
                                mort_obj, exposure) {
  valuation_year <- as.integer(max(expanded$Calendar_year))
  exp_vec <- stats::setNames(as.numeric(exposure$Exposure),
                             as.character(exposure$Origin_year))
  if (length(late_model$rates) == 0L) return(empty_ledger())
  rows <- list()
  origins <- seq.int(parameter$first_orig_year, parameter$last_orig_year)
  n_names <- names(late_model$rates)
  n_names <- n_names[order(as.integer(n_names))]
  for (o in origins) {
    eo <- as.numeric(exp_vec[as.character(o)] %||% 0)
    if (is.na(eo) || eo <= 0) next
    for (n_ch in n_names) {
      n <- as.integer(n_ch)
      t_become <- as.integer(o + n - 1L)
      if (t_become <= valuation_year) next
      mu <- late_model$rates[[n_ch]] * eo
      if (mu <= 0) next
      count <- stats::rpois(1L, mu)
      if (count <= 0L) next
      for (kk in seq_len(count)) {
        donor <- pick_donor(late_model, n)
        if (is.null(donor)) next
        claim_id <- sprintf("Spaet_%d_%d_%d_%d", o, t_become, n, kk)
        if (abs(donor$pay_idx) > 1e-12) {
          rows[[length(rows) + 1L]] <- data.frame(
            Claim_id = claim_id, Origin_year = as.integer(o),
            Calendar_year = as.integer(t_become), bekannt = "unbekannt",
            Art = "Schaden", Segment = "Groß",
            betrag_index = as.numeric(donor$pay_idx), stringsAsFactors = FALSE)
        }
        if (isTRUE(parameter$use_annuities) && !is.na(donor$annuity_key)) {
          ids <- annuity_map[[donor$annuity_key]]
          if (length(ids) > 0L) {
            pick <- ids[if (length(ids) == 1L) 1L else sample.int(length(ids), 1L)]
            prow <- pool_of_annuities[pick, , drop = FALSE]
            contract <- contract_from_pool_row(prow, recognition_year = t_become)
            flow <- annuity_flow_stochastic(contract, indices, mort_obj,
                                            output_from_year = t_become)
            if (nrow(flow) > 0L) {
              for (j in seq_len(nrow(flow))) {
                rows[[length(rows) + 1L]] <- data.frame(
                  Claim_id = claim_id, Origin_year = as.integer(o),
                  Calendar_year = as.integer(flow$Calendar_year[j]),
                  bekannt = "unbekannt", Art = "Rente", Segment = "Groß",
                  betrag_index = flow$Betrag[j] /
                    transition_factor(indices, flow$Calendar_year[j], "gross"),
                  stringsAsFactors = FALSE)
              }
            }
          }
        }
        stream <- simulate_large_stream(
          claim_id = claim_id, origin_year = o, t0 = t_become,
          dev_state = 1L, rk_state = as.integer(donor$class_t0),
          next_calendar_year = t_become + 1L,
          indices = indices, parameter = parameter, pools = pools,
          pool_of_annuities = pool_of_annuities, annuity_map = annuity_map,
          mort_obj = mort_obj, bekannt = "unbekannt", segment_label = "Groß")
        if (nrow(stream) > 0L) rows[[length(rows) + 1L]] <- stream
      }
    }
  }
  if (length(rows) == 0L) return(empty_ledger())
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}
