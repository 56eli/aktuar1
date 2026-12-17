# Ein Lauf von sicr 1.1.1 (Methode A) auf daten/ und parameter/ des Repos.
# Aufruf: Rscript vergleich/R/lauf_A.R <sicr-Verzeichnis> <n> <seed> <ausgabe.csv>
# Braucht data.table, dplyr, tidyr (Imports von sicr) und magrittr. Schreibt das Langformat von C/D, nur Großschäden:
# bekannt/Schaden = Claim_payments, bekannt/Rente = Active + Future_annuities_payments,
# unbekannt = Gross_sum (sicr trennt Spätgroßschäden nicht nach Schaden/Rente), Sicht brutto und netto.
suppressMessages({library(data.table); library(magrittr); library(dplyr); library(tidyr)})
a <- commandArgs(TRUE); stopifnot(length(a) == 4L)
for (f in setdiff(list.files(file.path(a[1], "R"), "\\.R$", full.names = TRUE),
                  file.path(a[1], "R", c("Excel_Output.R", "plots.R")))) source(f)
for (f in list.files("daten", "\\.rda$", full.names = TRUE)) load(f)
source("parameter/parameter.R"); v <- parameter; v$n <- as.integer(a[2]); v$seed <- as.integer(a[3])
ecd <- prepare_data(claims_data = claims_data_xmpl, indices = indices_xmpl, threshold = v$threshold,
  first_orig_year = v$first_orig_year, last_orig_year = v$last_orig_year,
  expected_year_of_growing_large = v$expected_year_of_growing_large, reserve_classes = v$reserve_classes,
  pool_of_annuities = pool_of_annuities_xmpl)
pools <- generate_pools(extended_claims_data = ecd, reserve_classes = v$reserve_classes,
  years_for_pools = v$years_for_pools, start_of_tail = v$start_of_tail, end_of_tail = v$end_of_tail,
  lower_outlier_limit = v$lower_outlier_limit, upper_outlier_limit = v$upper_outlier_limit,
  pool_of_annuities = pool_of_annuities_xmpl)
lcl <- generate_claims_list(extended_claims_data = ecd, first_orig_year = v$first_orig_year,
  last_orig_year = v$last_orig_year)
hist <- generate_history_per_claim(data = ecd, column = "Cl_payment_cal", first_orig_year = v$first_orig_year,
  last_orig_year = v$last_orig_year)
r <- sicr(n = v$n, large_claims_list = lcl, first_orig_year = v$first_orig_year, last_orig_year = v$last_orig_year,
  pools = pools, indices = indices_xmpl, history = hist, exposure = exposure_xmpl,
  years_for_ibnr_pools = v$years_for_ibnr_pools, active_annuities = active_annuities_xmpl,
  age_shift = age_shift_xmpl, mortality = mortality_xmpl, reinsurance = reinsurance_xmpl,
  seed = v$seed, progress = FALSE, summary = FALSE)
kc <- nrow(lcl); ib <- attr(r, "ibnr_list")
lang <- function(m, oy, status, art, sicht) {
  d <- as.data.frame(as.table(rowsum(m, oy))); names(d) <- c("Anfalljahr", "Zahlungsjahr", "Betrag")
  d <- d[d$Betrag != 0, ]; if (!nrow(d)) return(NULL)
  data.frame(Anfalljahr = as.integer(as.character(d$Anfalljahr)), Zahlungsjahr = as.integer(as.character(d$Zahlungsjahr)),
             Status = status, Art = art, Segment = "Groß", Sicht = sicht, Betrag = d$Betrag)
}
k <- seq_len(kc); u <- kc + seq_len(NROW(ib))
netto <- r[, , "Gross_sum"] - r[, , "Reinsurance_sum"]
out <- rbind(
  lang(r[k, , "Claim_payments"], lcl$Origin_year, "bekannt", "Schaden", "brutto"),
  lang(r[k, , "Active_annuities_payments"] + r[k, , "Future_annuities_payments"], lcl$Origin_year, "bekannt", "Rente", "brutto"),
  if (length(u)) lang(r[u, , "Gross_sum"], ib$Origin_year, "unbekannt", "Schaden+Rente", "brutto"),
  lang(netto[k, , drop = FALSE], lcl$Origin_year, "bekannt", "Schaden+Rente", "netto"),
  if (length(u)) lang(netto[u, , drop = FALSE], ib$Origin_year, "unbekannt", "Schaden+Rente", "netto"))
stopifnot(abs(sum(out$Betrag[out$Sicht == "brutto"]) - sum(r[, , "Gross_sum"])) < 1)
write.csv(out, a[4], row.names = FALSE, fileEncoding = "UTF-8")
