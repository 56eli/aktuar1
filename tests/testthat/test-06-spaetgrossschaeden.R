test_that("Additives Modell berechnet Raten je Abwicklungsjahr und Exposure", {
  expanded <- data.frame(
    Claim_id = c(rep("C1", 3), rep("C2", 2), "C3"),
    Origin_year = c(rep(2000L, 3), rep(2001L, 2), 2002L),
    Calendar_year = c(2000L, 2001L, 2002L, 2001L, 2002L, 2002L),
    Cl_payment_idx = c(0, 100, 0, 200, 0, 300),
    reserve_idx = c(450, 500, 0, 500, 0, 500),
    stringsAsFactors = FALSE
  )
  info <- data.frame(
    Claim_id = c("C1", "C2", "C3"),
    Origin_year = c(2000L, 2001L, 2002L),
    t0 = c(2001L, 2001L, 2002L),
    is_large = TRUE, segment = "Groß", stringsAsFactors = FALSE)
  exposure <- data.frame(Origin_year = 2000:2002,
                         Exposure = c(1000, 2000, 3000))
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2002L,
                      years_for_ibnr_pools = 2000:2002,
                      expected_year_of_growing_large = 2L,
                      start_of_tail = 3L, end_of_tail = 5L)
  idx <- constant_indices(1999L, 2010L)
  lm <- build_late_large_model(info, expanded, idx, p, list(), exposure)
  # dev 1: 2 Ereignisse / Exposure 2000..2002 = 2 / 6000
  # dev 2: 1 Ereignis / Exposure 2000..2001 = 1 / 3000
  expect_equal(lm$rates[["1"]], 2 / 6000, tolerance = 1e-12)
  expect_equal(lm$rates[["2"]], 1 / 3000, tolerance = 1e-12)

  # Fallback auf expected_year_of_growing_large, wenn kein Treffer fuer n.
  lm2 <- list(donors = list("3" = data.frame(
    Claim_id = "X", dev_origin = 3L, t0 = 2002L, pay_idx = 7,
    class_t0 = 2L, annuity_key = NA_character_, stringsAsFactors = FALSE)),
    fallback_dev = 3L, rates = numeric(0))
  set.seed(1)
  d <- pick_donor(lm2, 9L)
  expect_equal(d$Claim_id, "X")
})

test_that("Spaetgrossschaeden werden als unbekannte Grossschaeden simuliert", {
  expanded <- data.frame(
    Claim_id = "C1", Origin_year = 2002L, Calendar_year = 2002L,
    Cl_payment_idx = 0, reserve_idx = 0, stringsAsFactors = FALSE)
  info <- data.frame(Claim_id = "C1", Origin_year = 2002L,
                     t0 = NA_integer_, is_large = FALSE,
                     segment = "Basis", stringsAsFactors = FALSE)
  exposure <- data.frame(Origin_year = c(2000L, 2001L, 2002L),
                         Exposure = c(1000, 2000, 5000))
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2002L,
                      start_of_tail = 3L, end_of_tail = 5L,
                      years_for_ibnr_pools = 2000:2002)
  idx <- constant_indices(1999L, 2020L)
  late_model <- list(
    rates = c("2" = 0.002),  # mu = 0.002 * 5000 = 10
    donors = list("2" = data.frame(
      Claim_id = "D1", dev_origin = 2L, t0 = 2001L, pay_idx = 100,
      class_t0 = 2L, annuity_key = NA_character_, stringsAsFactors = FALSE)),
    fallback_dev = 2L, window = 2000:2002)
  pools <- list(
    regular = list("1_2" = data.frame(
      cl_pay_idx = 10, rk_next = 2L, annuity_key = NA_character_,
      stringsAsFactors = FALSE)),
    tail = list("2" = data.frame(
      z_m1 = 20, rk_next = 2L, annuity_key = NA_character_,
      stringsAsFactors = FALSE)),
    M = 2L, T = 5L, n_regular = 1L, n_tail = 1L)
  mort <- prepare_mortality(
    data.frame(Gender = rep(c("m", "f"), each = 2L),
               Age = rep(c(0L, 121L), 2L),
               Probability = rep(c(0.001, 1), 2L)),
    data.frame(Gender = c("m", "f"), Birth_year = c(1950L, 1950L),
               Age_shift = c(0L, 0L)))
  set.seed(42)
  out <- simulate_late_large(info, expanded, idx, p, pools, late_model,
                             data.frame(), list(), mort, exposure)
  expect_true(nrow(out) > 0L)
  expect_true(all(out$Segment == "Groß"))
  expect_true(all(out$bekannt == "unbekannt"))
  expect_true(all(grepl("^Spaet_", out$Claim_id)))
  expect_true(all(out$Calendar_year >= 2003L))
  expect_true(any(out$Art == "Schaden"))
})
