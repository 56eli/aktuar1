# Rueckversicherung (Bericht 2.6): Quotenanteil und Schadenexzedent pro
# Risiko mit indexierter Prioritaet und Haftstrecke. Die Abbildung ist eine
# eigene, in METHODE.md begruendete Auslegung der Vertragsfelder.

apply_reinsurance <- function(ledger, reinsurance, indices, parameter) {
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
  grp <- paste(ledger$Claim_id, ledger$Calendar_year, sep = "||")
  # Fuer Basisschaeden wird kein Einzel-Schadenexzedent modelliert, da die
  # Grossschadengrenze unterhalb der kleinsten RV-Prioritaet liegt (2.2).
  trow <- match(ledger$Origin_year, reinsurance$Origin_year)
  q <- reinsurance$Quota_share[trow]
  q[is.na(q)] <- 0
  prio <- reinsurance$Priority[trow]
  prio[is.na(prio)] <- 0
  limit <- reinsurance$Limit[trow]
  limit[is.na(limit)] <- 0
  base_year <- reinsurance$Base_year[trow]
  base_year[is.na(base_year)] <- ledger$Origin_year[is.na(base_year)]
  margin <- reinsurance$Margin[trow]
  margin[is.na(margin)] <- 0
  margin_type <- reinsurance$Margin_type[trow]
  margin_type[is.na(margin_type)] <- "none"

  gross <- deindex_amount(ledger$betrag_index, ledger$Calendar_year, indices)
  quota_ceded <- q * gross
  xl_ceded <- numeric(nrow(ledger))

  xl_eligible <- ledger$Segment %in% c("Groß", "Sonder") &
    !is.na(ledger$Claim_id) & prio > 0 & limit > 0
  if (any(xl_eligible)) {
    ord <- order(ledger$Claim_id[xl_eligible],
                 ledger$Calendar_year[xl_eligible])
    idx_all <- which(xl_eligible)[ord]
    claim_ids <- unique(ledger$Claim_id[idx_all])
    for (cid in claim_ids) {
      idx <- idx_all[ledger$Claim_id[idx_all] == cid]
      years <- sort(unique(ledger$Calendar_year[idx]))
      cum_gross <- 0
      cum_xl <- 0
      for (yr in years) {
        sel <- idx[ledger$Calendar_year[idx] == yr]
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
  ledger$Betrag_brutto <- gross
  ledger$Betrag_zediert <- quota_ceded + xl_ceded
  ledger$Betrag_netto <- ledger$Betrag_brutto - ledger$Betrag_zediert
  ledger
}
