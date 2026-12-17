# Grossschaeden (Bericht 2.4): Pools, Nachlaufpool und Sampling.

build_large_pools <- function(expanded, info, indices, parameter, annuity_map) {
  M <- as.integer(parameter$start_of_tail) - 1L
  T_end <- as.integer(parameter$end_of_tail)
  valuation_year <- as.integer(max(expanded$Calendar_year))
  years_pool <- parameter$years_for_pools
  reserve_classes <- parameter$reserve_classes
  large_info <- info[info$segment == "Groß", , drop = FALSE]
  large_ids <- large_info$Claim_id
  if (length(large_ids) == 0L) {
    return(list(regular = list(), tail = list(), M = M, T = T_end,
                n_regular = 0L, n_tail = 0L))
  }
  sp <- split(expanded, expanded$Claim_id)
  sp <- sp[names(sp) %in% large_ids]
  info_match <- match(names(sp), info$Claim_id)
  reg_list <- list(); tail_list <- list()
  n_reg <- 0L; n_tail <- 0L
  for (i in seq_along(sp)) {
    x <- sp[[i]]
    x <- x[order(x$Calendar_year), , drop = FALSE]
    ci <- info[info_match[i], , drop = FALSE]
    t0 <- ci$t0
    if (is.na(t0) || nrow(x) < 2L) next
    y <- x$Calendar_year
    ok <- y >= t0 & y < valuation_year &
      (y + 1L) %in% years_pool
    if (!any(ok)) next
    pos <- which(ok)
    for (j in pos) {
      # Nur Transitionen mit tatsaechlich vorhandenem Folgejahr im Raster.
      if (j + 1L > nrow(x) || x$Calendar_year[j + 1L] != x$Calendar_year[j] + 1L) next
      dev <- as.integer(x$Calendar_year[j] - t0 + 1L)
      rk <- reserve_class(x$reserve_idx[j], reserve_classes)
      rk_next <- reserve_class(x$reserve_idx[j + 1L], reserve_classes)
      pay_idx <- x$Cl_payment_idx[j + 1L]
      if (is.finite(parameter$lower_outlier_limit) &&
          pay_idx < parameter$lower_outlier_limit) next
      if (is.finite(parameter$upper_outlier_limit) &&
          pay_idx > parameter$upper_outlier_limit) next
      ann_key <- lookup_annuity_key(annuity_map, x$Claim_id[[1L]],
                                    x$Calendar_year[j + 1L])
      if (dev < M) {
        n_reg <- n_reg + 1L
        reg_list[[n_reg]] <- data.frame(
          dev = dev, rk = rk, cl_pay_idx = pay_idx, rk_next = rk_next,
          annuity_key = ann_key, stringsAsFactors = FALSE)
      } else if (dev <= T_end - 1L) {
        # Zahlung im Folgejahr hat Grossschaden-Abwicklungsjahr dev + 1.
        j_tail <- (dev + 1L) - M
        factor <- (T_end - M) / (T_end - M - j_tail + 1)
        n_tail <- n_tail + 1L
        tail_list[[n_tail]] <- data.frame(
          rk = rk, z_m1 = pay_idx * factor, rk_next = rk_next,
          annuity_key = ann_key, stringsAsFactors = FALSE)
      }
    }
  }
  regular <- list(); tail <- list()
  if (length(reg_list) > 0L) {
    reg_df <- do.call(rbind, reg_list)
    keys <- paste(reg_df$dev, reg_df$rk, sep = "_")
    regular <- split(reg_df[, c("cl_pay_idx", "rk_next", "annuity_key"),
                            drop = FALSE], keys)
    regular <- lapply(regular, function(d) { rownames(d) <- NULL; d })
  }
  if (length(tail_list) > 0L) {
    tail_df <- do.call(rbind, tail_list)
    keys <- as.character(tail_df$rk)
    tail <- split(tail_df[, c("z_m1", "rk_next", "annuity_key"),
                          drop = FALSE], keys)
    tail <- lapply(tail, function(d) { rownames(d) <- NULL; d })
  }
  list(regular = regular, tail = tail, M = M, T = T_end,
       n_regular = n_reg, n_tail = n_tail)
}

select_pool_df <- function(pools, dev, rk) {
  M <- pools$M
  if (dev < M) {
    key <- paste(dev, rk, sep = "_")
    if (!is.null(pools$regular[[key]])) {
      return(list(df = pools$regular[[key]], is_tail = FALSE))
    }
    # Reserveklasse 1 (Reserve 0) ist sehr duenn besetzt. Statt in eine
    # benachbarte, deutlich groessere Klasse auszuweichen, werden alle
    # Beobachtungen der Klasse 1 ueber alle Abwicklungsjahre genutzt; fehlen
    # sie ganz, wird keine Zahlung angenommen.
    if (rk == 1L) {
      keys <- names(pools$regular)
      if (length(keys) > 0L) {
        cls <- as.integer(sub("^.*_", "", keys))
        k1 <- keys[cls == 1L]
        if (length(k1) > 0L) {
          df <- do.call(rbind, pools$regular[k1])
          rownames(df) <- NULL
          return(list(df = df, is_tail = FALSE))
        }
      }
      return(list(df = data.frame(cl_pay_idx = 0, rk_next = 1L,
                                  annuity_key = NA_character_,
                                  stringsAsFactors = FALSE),
                  is_tail = FALSE))
    }
    # Fallback 1: gleiches Abwicklungsjahr, naechste Reserveklasse.
    prefix <- paste0(dev, "_")
    keys <- names(pools$regular)[startsWith(names(pools$regular), prefix)]
    if (length(keys) > 0L) {
      cls <- as.integer(sub("^.*_", "", keys))
      best <- keys[order(abs(cls - rk), cls)][1L]
      return(list(df = pools$regular[[best]], is_tail = FALSE))
    }
    # Fallback 2: Nachlaufpool als Auffangpool.
    return(select_pool_df(list(regular = list(), tail = pools$tail,
                               M = M, T = pools$T), M, rk))
  }
  key <- as.character(rk)
  if (!is.null(pools$tail[[key]])) {
    return(list(df = pools$tail[[key]], is_tail = TRUE))
  }
  if (rk == 1L) {
    keys <- names(pools$regular)
    if (length(keys) > 0L) {
      cls <- as.integer(sub("^.*_", "", keys))
      k1 <- keys[cls == 1L]
      if (length(k1) > 0L) {
        df <- do.call(rbind, pools$regular[k1])
        rownames(df) <- NULL
        return(list(df = df, is_tail = FALSE))
      }
    }
    return(list(df = data.frame(z_m1 = 0, rk_next = 1L,
                                annuity_key = NA_character_,
                                stringsAsFactors = FALSE),
                is_tail = TRUE))
  }
  keys <- names(pools$tail)
  if (length(keys) > 0L) {
    cls <- as.integer(keys)
    best <- keys[order(abs(cls - rk), cls)][1L]
    return(list(df = pools$tail[[best]], is_tail = TRUE))
  }
  NULL
}

draw_pool_observation <- function(pools, dev, rk, T_end) {
  sel <- select_pool_df(pools, dev, rk)
  if (is.null(sel) || nrow(sel$df) == 0L) {
    return(list(pay_idx = 0, rk_next = rk, annuity_key = NA_character_,
                is_tail = dev >= pools$M, missing = TRUE))
  }
  idx <- sample.int(nrow(sel$df), 1L)
  row <- sel$df[idx, , drop = FALSE]
  if (sel$is_tail) {
    j_tail <- (dev + 1L) - pools$M
    factor <- (T_end - pools$M - j_tail + 1) / (T_end - pools$M)
    pay_idx <- as.numeric(row$z_m1) * max(0, factor)
  } else {
    pay_idx <- as.numeric(row$cl_pay_idx)
  }
  list(pay_idx = pay_idx, rk_next = as.integer(row$rk_next),
       annuity_key = if (is.na(row$annuity_key)) NA_character_ else row$annuity_key,
       is_tail = sel$is_tail, missing = FALSE)
}

simulate_large_stream <- function(claim_id, origin_year, t0, dev_state,
                                  rk_state, next_calendar_year, indices,
                                  parameter, pools, pool_of_annuities,
                                  annuity_map, mort_obj, bekannt,
                                  segment_label) {
  M <- pools$M
  T_end <- pools$T
  empty <- data.frame(
    Claim_id = character(0), Origin_year = integer(0),
    Calendar_year = integer(0), bekannt = character(0), Art = character(0),
    Segment = character(0), betrag_index = numeric(0),
    stringsAsFactors = FALSE)
  if (dev_state > T_end - 1L) return(empty)
  rows <- list()
  k <- 0L
  c_year <- as.integer(next_calendar_year)
  repeat {
    if (dev_state > T_end - 1L) break
    obs <- draw_pool_observation(pools, dev_state, rk_state, T_end)
    if (!is.null(obs$pay_idx) && abs(obs$pay_idx) > 1e-12) {
      k <- k + 1L
      rows[[k]] <- data.frame(
        Claim_id = as.character(claim_id),
        Origin_year = as.integer(origin_year),
        Calendar_year = as.integer(c_year),
        bekannt = bekannt, Art = "Schaden", Segment = segment_label,
        betrag_index = as.numeric(obs$pay_idx), stringsAsFactors = FALSE)
    }
    if (isTRUE(parameter$use_annuities) && !is.na(obs$annuity_key)) {
      ids <- annuity_map[[obs$annuity_key]]
      if (length(ids) > 0L) {
        pick <- ids[if (length(ids) == 1L) 1L else sample.int(length(ids), 1L)]
        prow <- pool_of_annuities[pick, , drop = FALSE]
        contract <- contract_from_pool_row(prow, recognition_year = c_year)
        flow <- annuity_flow_stochastic(contract, indices, mort_obj,
                                        output_from_year = c_year)
        if (nrow(flow) > 0L) {
          for (jj in seq_len(nrow(flow))) {
            k <- k + 1L
            rows[[k]] <- data.frame(
              Claim_id = as.character(claim_id),
              Origin_year = as.integer(origin_year),
              Calendar_year = as.integer(flow$Calendar_year[jj]),
              bekannt = bekannt, Art = "Rente", Segment = segment_label,
              betrag_index = flow$Betrag[jj] /
                transition_factor(indices, flow$Calendar_year[jj], "gross"),
              stringsAsFactors = FALSE)
          }
        }
      }
    }
    rk_state <- obs$rk_next
    dev_state <- dev_state + 1L
    c_year <- c_year + 1L
  }
  if (length(rows) == 0L) return(empty)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

simulate_known_large <- function(info, indices, parameter, pools,
                                 active_annuities, pool_of_annuities,
                                 annuity_map, mort_obj) {
  valuation_year <- as.integer(parameter$last_orig_year)
  empty <- data.frame(
    Claim_id = character(0), Origin_year = integer(0),
    Calendar_year = integer(0), bekannt = character(0), Art = character(0),
    Segment = character(0), betrag_index = numeric(0),
    stringsAsFactors = FALSE)
  li <- info[info$segment == "Groß" & info$last_year == valuation_year, ,
             drop = FALSE]
  li <- li[order(li$Origin_year, claim_sort_key(li$Claim_id), li$Claim_id), ,
           drop = FALSE]
  rows <- list()
  k <- 0L
  for (i in seq_len(nrow(li))) {
    ci <- li[i, , drop = FALSE]
    if (is.na(ci$dev_large_2023)) next
    stream <- simulate_large_stream(
      claim_id = ci$Claim_id, origin_year = ci$Origin_year,
      t0 = ci$t0, dev_state = as.integer(ci$dev_large_2023),
      rk_state = as.integer(ci$class_2023),
      next_calendar_year = valuation_year + 1L,
      indices = indices, parameter = parameter, pools = pools,
      pool_of_annuities = pool_of_annuities, annuity_map = annuity_map,
      mort_obj = mort_obj, bekannt = "bekannt", segment_label = "Groß")
    if (nrow(stream) > 0L) {
      rows[[length(rows) + 1L]] <- stream
    }
  }
  known_large <- if (length(rows) > 0L) do.call(rbind, rows) else empty

  # Anerkannte, aktive Renten auf bekannten Grossschaeden (Bericht 2.4.6).
  rente_rows <- list()
  if (isTRUE(parameter$use_annuities)) {
    ids <- li$Claim_id
    aa <- active_annuities[active_annuities$Claim_id %in% ids, , drop = FALSE]
    aa <- aa[order(aa$Origin_year, aa$Claim_id, aa$Annuity_id), , drop = FALSE]
    for (i in seq_len(nrow(aa))) {
      row <- aa[i, , drop = FALSE]
      contract <- contract_from_active(row, valuation_year)
      flow <- annuity_flow_stochastic(contract, indices, mort_obj,
                                      output_from_year = valuation_year + 1L)
      if (nrow(flow) == 0L) next
      for (j in seq_len(nrow(flow))) {
        rente_rows[[length(rente_rows) + 1L]] <- data.frame(
          Claim_id = as.character(row$Claim_id),
          Origin_year = as.integer(row$Origin_year),
          Calendar_year = as.integer(flow$Calendar_year[j]),
          bekannt = "bekannt", Art = "Rente", Segment = "Groß",
          betrag_index = flow$Betrag[j] /
            transition_factor(indices, flow$Calendar_year[j], "gross"),
          stringsAsFactors = FALSE)
      }
    }
  }
  if (length(rente_rows) > 0L) {
    known_large <- rbind(known_large, do.call(rbind, rente_rows))
  }
  rownames(known_large) <- NULL
  known_large
}
