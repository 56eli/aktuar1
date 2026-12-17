# Zusammenfuehren der Cashflow-Bausteine, Rueckversicherung, Langformat und
# reproduzierbarer Einstieg.

simulate_sonder_deterministic <- function(info, indices, parameter) {
  valuation_year <- as.integer(parameter$last_orig_year)
  si <- info[info$is_sonder & info$last_year == valuation_year, , drop = FALSE]
  empty <- data.frame(Claim_id = character(0), Origin_year = integer(0),
                      Calendar_year = integer(0), bekannt = character(0),
                      Art = character(0), Segment = character(0),
                      betrag_index = numeric(0), stringsAsFactors = FALSE)
  if (nrow(si) == 0L) return(empty)
  rows <- list()
  for (i in seq_len(nrow(si))) {
    r <- si[i, , drop = FALSE]
    if (r$reserve_2023 <= 0) next
    cl_idx <- index_amount(r$cl_reserve_2023, valuation_year, indices)
    an_idx <- index_amount(r$an_reserve_2023, valuation_year, indices)
    if (abs(cl_idx) > 1e-12) {
      rows[[length(rows) + 1L]] <- data.frame(
        Claim_id = r$Claim_id, Origin_year = as.integer(r$Origin_year),
        Calendar_year = valuation_year + 1L, bekannt = "bekannt",
        Art = "Schaden", Segment = "Sonder", betrag_index = cl_idx,
        stringsAsFactors = FALSE)
    }
    if (abs(an_idx) > 1e-12) {
      rows[[length(rows) + 1L]] <- data.frame(
        Claim_id = r$Claim_id, Origin_year = as.integer(r$Origin_year),
        Calendar_year = valuation_year + 1L, bekannt = "bekannt",
        Art = "Rente", Segment = "Sonder", betrag_index = an_idx,
        stringsAsFactors = FALSE)
    }
  }
  if (length(rows) == 0L) return(empty)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

empty_ledger_all <- function() {
  data.frame(Claim_id = character(0), Origin_year = integer(0),
             Calendar_year = integer(0), bekannt = character(0),
             Art = character(0), Segment = character(0),
             betrag_index = numeric(0), stringsAsFactors = FALSE)
}

bind_ledgers <- function(parts) {
  parts <- Filter(function(x) is.data.frame(x) && nrow(x) > 0L, parts)
  if (length(parts) == 0L) return(empty_ledger_all())
  out <- do.call(rbind, parts)
  rownames(out) <- NULL
  out
}

aggregate_cashflow_view <- function(ledger, value_col) {
  if (nrow(ledger) == 0L) {
    return(data.frame(
      Anfalljahr = integer(0), Kalenderjahr_der_Zahlung = integer(0),
      bekannt_unbekannt = character(0), Schaden_Rente = character(0),
      Segment = character(0), Betrag = numeric(0), stringsAsFactors = FALSE))
  }
  df <- data.frame(
    Anfalljahr = ledger$Origin_year,
    Kalenderjahr_der_Zahlung = ledger$Calendar_year,
    bekannt_unbekannt = ledger$bekannt,
    Schaden_Rente = ledger$Art,
    Segment = ledger$Segment,
    Betrag = ledger[[value_col]],
    stringsAsFactors = FALSE)
  out <- stats::aggregate(Betrag ~ Anfalljahr + Kalenderjahr_der_Zahlung +
                            bekannt_unbekannt + Schaden_Rente + Segment,
                          data = df, FUN = sum)
  out <- out[order(out$Anfalljahr, out$Kalenderjahr_der_Zahlung,
                   match(out$Segment, c("Basis", "Groß", "Sonder")),
                   match(out$bekannt_unbekannt, c("bekannt", "unbekannt")),
                   match(out$Schaden_Rente, c("Schaden", "Rente"))), ,
             drop = FALSE]
  out$Betrag <- round(out$Betrag, 2)
  # Alle Sichten behalten dieselbe Schluesselmenge, auch wenn ein Betrag nach
  # Rundung 0.00 ist; so sind brutto/zediert/netto zeilenweise vergleichbar.
  rownames(out) <- NULL
  out
}

summarise_views <- function(views) {
  parts <- list()
  for (nm in names(views)) {
    v <- views[[nm]]
    if (nrow(v) == 0L) next
    agg <- stats::aggregate(Betrag ~ Segment + bekannt_unbekannt + Schaden_Rente,
                            data = v, FUN = sum)
    agg$Sicht <- nm
    agg <- agg[, c("Sicht", "Segment", "bekannt_unbekannt",
                   "Schaden_Rente", "Betrag")]
    parts[[length(parts) + 1L]] <- agg
  }
  if (length(parts) == 0L) {
    return(data.frame(Sicht = character(0), Segment = character(0),
                      bekannt_unbekannt = character(0),
                      Schaden_Rente = character(0), Betrag = numeric(0),
                      stringsAsFactors = FALSE))
  }
  out <- do.call(rbind, parts)
  out$Betrag <- round(out$Betrag, 2)
  out <- out[order(out$Sicht, match(out$Segment, c("Basis", "Groß", "Sonder")),
                   match(out$bekannt_unbekannt, c("bekannt", "unbekannt")),
                   match(out$Schaden_Rente, c("Schaden", "Rente"))), , drop = FALSE]
  rownames(out) <- NULL
  out
}

run_simulation <- function(data_dir = "daten",
                           parameter_file = "parameter/parameter.R",
                           output_dir = "ergebnisse",
                           inputs = NULL,
                           parameter = NULL,
                           save_output = TRUE,
                           max_index_year = NULL) {
  if (is.null(inputs)) {
    inputs <- load_inputs(data_dir, parameter_file, parameter = parameter)
  } else if (!is.null(parameter)) {
    inputs$parameter <- parameter
  }
  parameter <- inputs$parameter
  max_year <- max_index_year %||% (max(inputs$historic_indices$Calendar_year) + 260L)
  indices <- build_indices(inputs$historic_indices, parameter, max_year = max_year)

  prepared <- prepare_claims(inputs$claims, indices, parameter)
  info <- prepared$info
  expanded <- add_basis_payment_flags(prepared$claims, info)
  valuation_year <- prepared$valuation_year

  mort_obj <- prepare_mortality(inputs$mortality, inputs$age_shift)
  annuity_map <- build_annuity_recognition_map(inputs$pool_of_annuities)

  set.seed(as.integer(parameter$seed))

  triangle <- build_basis_triangle(expanded, info, indices, parameter)
  basis_schaden <- project_basis_claims(triangle, info, indices, parameter)
  basis_rente_known <- simulate_basis_rente_known(
    inputs$active_annuities, info, indices, mort_obj, parameter)
  basis_rente_unknown <- simulate_basis_rente_unknown(
    inputs$pool_of_annuities, info, inputs$exposure, indices, mort_obj,
    parameter)

  pools <- build_large_pools(expanded, info, indices, parameter, annuity_map)
  known_large <- simulate_known_large(
    info, indices, parameter, pools, inputs$active_annuities,
    inputs$pool_of_annuities, annuity_map, mort_obj)

  late_model <- build_late_large_model(
    info, expanded, indices, parameter, annuity_map, inputs$exposure)
  late_large <- simulate_late_large(
    info, expanded, indices, parameter, pools, late_model,
    inputs$pool_of_annuities, annuity_map, mort_obj, inputs$exposure)

  sonder <- simulate_sonder_deterministic(info, indices, parameter)

  ledger <- bind_ledgers(list(basis_schaden, basis_rente_known,
                              basis_rente_unknown, known_large, late_large,
                              sonder))
  if (nrow(ledger) > 0L) {
    ledger <- ledger[ledger$Calendar_year > valuation_year, , drop = FALSE]
  }
  ledger <- apply_reinsurance(ledger, inputs$reinsurance, indices, parameter)

  brutto <- aggregate_cashflow_view(ledger, "Betrag_brutto")
  zediert <- aggregate_cashflow_view(ledger, "Betrag_zediert")
  netto <- aggregate_cashflow_view(ledger, "Betrag_netto")
  zusammenfassung <- summarise_views(list(brutto = brutto,
                                          zediert = zediert,
                                          netto = netto))

  if (isTRUE(save_output)) {
    ensure_dir(output_dir)
    write.csv(brutto, file.path(output_dir, "cashflows_brutto.csv"),
              row.names = FALSE, fileEncoding = "UTF-8")
    if (isTRUE(parameter$use_reinsurance)) {
      write.csv(zediert, file.path(output_dir, "cashflows_zediert.csv"),
                row.names = FALSE, fileEncoding = "UTF-8")
      write.csv(netto, file.path(output_dir, "cashflows_netto.csv"),
                row.names = FALSE, fileEncoding = "UTF-8")
    }
    write.csv(zusammenfassung, file.path(output_dir, "zusammenfassung.csv"),
              row.names = FALSE, fileEncoding = "UTF-8")
  }

  list(
    ledger = ledger,
    brutto = brutto,
    zediert = zediert,
    netto = netto,
    zusammenfassung = zusammenfassung,
    info = info,
    expanded = expanded,
    indices = indices,
    pools = pools,
    late_model = late_model,
    basis_triangle = triangle,
    parameter = parameter,
    valuation_year = valuation_year,
    n_claims = nrow(info),
    n_large = sum(info$is_large),
    n_sonder = sum(info$is_sonder)
  )
}
