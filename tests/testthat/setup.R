wurzel <- normalizePath(file.path("..", ".."))
for (f in c("daten.R", "pools.R", "renten.R", "gross.R", "basis.R", "sonder.R", "rueckversicherung.R", "reservierung.R"))
  source(file.path(wurzel, "R", f))
p_test <- list(reserve_classes = c(1, 200001, 400001, 700001, 1400001), start_of_tail = 17L, end_of_tail = 50L,
               years_for_pools = 2000:2030, lower_outlier_limit = -Inf, upper_outlier_limit = Inf, threshold = 400000)
schaden <- function(id, oy, jahre, zahl, res) data.frame(Claim_id = id, Origin_year = oy, Calendar_year = jahre,
  Cl_payment_cal = zahl, An_payment_cal = 0, Cl_reserve = res, An_reserve = 0, stringsAsFactors = FALSE)
tf_eins <- setNames(rep(1, 401), 1900:2300)
