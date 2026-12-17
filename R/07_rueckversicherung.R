# Rueckversicherung (Bericht 2.6): Quotenanteil und Schadenexzedent pro
# Risiko mit indexierter Prioritaet und Haftstrecke. Die Abbildung ist eine
# eigene, in METHODE.md begruendete Auslegung der Vertragsfelder.

empty_reinsurance_history <- function() {
  data.frame(Claim_id = character(0), Origin_year = integer(0),
             Calendar_year = integer(0), bekannt = character(0),
             Art = character(0), Segment = character(0),
             betrag_index = numeric(0), stringsAsFactors = FALSE)
}

# Historische Bruttozahlungen der Gross-/Sonderschäden bis zum Bewertungsjahr
# als Ledger im selben (indexierten) Format wie die zukünftigen Cashflows.
# Dadurch laufen sie durch dieselbe kumulierte XL-Logik wie die Zukunft.
build_reinsurance_history <- function(expanded, info, valuation_year) {
  if (nrow(expanded) == 0L || nrow(info) == 0L) {
    return(empty_reinsurance_history())
  }
  ids <- info$Claim_id[info$segment %in% c("Groß", "Sonder")]
  if (length(ids) == 0L) return(empty_reinsurance_history())
  h <- expanded[expanded$Claim_id %in% ids &
                  expanded$Calendar_year <= as.integer(valuation_year), ,
                drop = FALSE]
  if (nrow(h) == 0L) return(empty_reinsurance_history())
  pay_idx <- h$Cl_payment_idx + h$An_payment_idx
  keep <- abs(pay_idx) > 1e-12
  if (!any(keep)) return(empty_reinsurance_history())
  h <- h[keep, , drop = FALSE]
  seg <- info$segment[match(h$Claim_id, info$Claim_id)]
  out <- data.frame(
    Claim_id = as.character(h$Claim_id),
    Origin_year = as.integer(h$Origin_year),
    Calendar_year = as.integer(h$Calendar_year),
    bekannt = "bekannt", Art = "Schaden", Segment = seg,
    betrag_index = as.numeric(pay_idx[keep]),
    stringsAsFactors = FALSE)
  rownames(out) <- NULL
  out
}

apply_reinsurance <- function(ledger, reinsurance, indices, parameter,
                              history = NULL) {
  if (nrow(ledger) == 0L) {
    ledger$Betrag_brutto <- numeric(0)
    ledger$Betrag_zediert <- numeric(0)
    ledger$Betrag_netto <- numeric(0)
    return(ledger)
  }
  if (!isTRUE(parameter$use_reinsurance)) {
    ledger$Betrag_brutto <- deindex_amount(ledger$betrag_index,
                                           ledger$Calendar_year, indices)
    ledger$Betrag_zediert <- 0
    ledger$Betrag_netto <- ledger$Betrag_brutto
    return(ledger)
  }
  base_cols <- c("Claim_id", "Origin_year", "Calendar_year", "bekannt",
                 "Art", "Segment", "betrag_index")
  work <- ledger[, base_cols, drop = FALSE]
  work$.is_future <- TRUE
  if (!is.null(history) && nrow(history) > 0L) {
    h <- history[, base_cols, drop = FALSE]
    h$.is_future <- FALSE
    work <- rbind(work, h)
  }

  # Fuer Basisschaeden wird kein Einzel-Schadenexzedent modelliert, da die
  # Grossschadengrenze unterhalb der kleinsten RV-Prioritaet liegt (2.2).
  trow <- match(work$Origin_year, reinsurance$Origin_year)
  q <- reinsurance$Quota_share[trow]
  q[is.na(q)] <- 0
  prio <- reinsurance$Priority[trow]
  prio[is.na(prio)] <- 0
  limit <- reinsurance$Limit[trow]
  limit[is.na(limit)] <- 0
  base_year <- reinsurance$Base_year[trow]
  base_year[is.na(base_year)] <- work$Origin_year[is.na(base_year)]
  margin <- reinsurance$Margin[trow]
  margin[is.na(margin)] <- 0
  margin_type <- reinsurance$Margin_type[trow]
  margin_type[is.na(margin_type)] <- "none"

  gross <- deindex_amount(work$betrag_index, work$Calendar_year, indices)
  quota_ceded <- q * gross
  xl_ceded <- numeric(nrow(work))

  xl_eligible <- work$Segment %in% c("Groß", "Sonder") &
    !is.na(work$Claim_id) & prio > 0 & limit > 0
  if (any(xl_eligible)) {
    ord <- order(work$Claim_id[xl_eligible],
                 work$Calendar_year[xl_eligible])
    idx_all <- which(xl_eligible)[ord]
    claim_ids <- unique(work$Claim_id[idx_all])
    for (cid in claim_ids) {
      idx <- idx_all[work$Claim_id[idx_all] == cid]
      years <- sort(unique(work$Calendar_year[idx]))
      cum_gross <- 0
      cum_xl <- 0
      for (yr in years) {
        sel <- idx[work$Calendar_year[idx] == yr]
        gross_yr <- sum(gross[sel])
        cum_gross <- cum_gross + gross_yr
        irow <- sel[1L]
        tf_re <- transition_factor(indices, yr, "re")
        tf_base <- transition_factor(indices, base_year[irow], "re")
        tf_ratio <- tf_re / tf_base
        prio_yr <- prio[irow] * (1 + margin[irow]) * tf_ratio
        limit_yr <- limit[irow] * tf_ratio
        retained_cum <- (1 - q[irow]) * cum_gross
        excess_cum <- min(max(retained_cum - prio_yr, 0), limit_yr)
        inc_xl <- max(0, excess_cum - cum_xl)
        if (inc_xl > 0) {
          w <- pmax(gross[sel], 0)
          if (sum(w) > 0) {
            xl_ceded[sel] <- inc_xl * (w / sum(w))
          } else if (abs(gross_yr) > 0) {
            xl_ceded[sel] <- inc_xl * (gross[sel] / gross_yr)
          }
          cum_xl <- cum_xl + inc_xl
        }
      }
    }
  }
  work$Betrag_brutto <- gross
  work$Betrag_zediert <- quota_ceded + xl_ceded
  work$Betrag_netto <- work$Betrag_brutto - work$Betrag_zediert
  out <- work[work$.is_future,
              c(base_cols, "Betrag_brutto", "Betrag_zediert", "Betrag_netto"),
              drop = FALSE]
  rownames(out) <- NULL
  out
}
