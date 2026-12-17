find_repo_root <- function(start = getwd()) {
  cur <- normalizePath(start)
  repeat {
    if (file.exists(file.path(cur, "parameter", "parameter.R")) &&
        dir.exists(file.path(cur, "R"))) return(cur)
    nxt <- dirname(cur)
    if (identical(nxt, cur)) stop("Repo-Wurzel nicht gefunden")
    cur <- nxt
  }
}

repo_root <- find_repo_root()
for (f in sort(list.files(file.path(repo_root, "R"),
                          pattern = "^[0-9][0-9]_.*\\.R$",
                          full.names = TRUE))) {
  source(f)
}

constant_indices <- function(from = 2000L, to = 2100L, t_gross = 1, t_re = 1) {
  yrs <- seq.int(from, to)
  data.frame(
    Calendar_year = yrs,
    Index_gross = rep(0, length(yrs)),
    Index_re = rep(0, length(yrs)),
    Transition_factor_gross = rep(t_gross, length(yrs)),
    Transition_factor_re = rep(t_re, length(yrs)),
    Transition_factor = rep(t_gross, length(yrs))
  )
}

test_parameter <- function(...) {
  base <- list(
    first_orig_year = 1989L,
    last_orig_year = 2023L,
    index_year = 2022L,
    threshold = 400000,
    reserve_classes = c(1, 200001, 400001, 700001, 1400001),
    expected_year_of_growing_large = 3L,
    index_gross_future = 0.03,
    index_re_future = 0.02,
    years_for_pools = 2014:2023,
    years_for_ibnr_pools = 2014:2023,
    start_of_tail = 17L,
    end_of_tail = 50L,
    lower_outlier_limit = -Inf,
    upper_outlier_limit = Inf,
    n = 1L,
    seed = 42L,
    use_annuities = TRUE,
    use_reinsurance = TRUE
  )
  over <- list(...)
  for (nm in names(over)) base[[nm]] <- over[[nm]]
  base
}

minimal_inputs <- function(parameter = NULL) {
  inp <- load_inputs(file.path(repo_root, "daten"),
                     file.path(repo_root, "parameter", "parameter.R"),
                     parameter = parameter)
  inp$claims <- load_rda_object(
    file.path(repo_root, "daten", "minimal_claims_data_xmpl.rda"),
    "minimal_claims_data_xmpl")
  inp$active_annuities <- load_rda_object(
    file.path(repo_root, "daten", "minimal_active_annuities_xmpl.rda"),
    "minimal_active_annuities_xmpl")
  inp$pool_of_annuities <- load_rda_object(
    file.path(repo_root, "daten", "minimal_pool_of_annuities_xmpl.rda"),
    "minimal_pool_of_annuities_xmpl")
  inp
}
