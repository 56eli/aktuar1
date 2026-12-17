test_that("Poolaufbau trennt Regel- und Nachlaufpool und skaliert den Nachlauf", {
  expanded <- data.frame(
    Claim_id = rep("L1", 4),
    Origin_year = rep(2000L, 4),
    Calendar_year = 2000:2003,
    Cl_payment_idx = c(0, 10, 20, 30),
    reserve_idx = c(450, 300, 100, 0),
    stringsAsFactors = FALSE
  )
  info <- data.frame(
    Claim_id = "L1", Origin_year = 2000L, t0 = 2000L,
    is_large = TRUE, segment = "Groß", stringsAsFactors = FALSE)
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2003L,
                      start_of_tail = 3L, end_of_tail = 5L,
                      years_for_pools = 2001:2003)
  idx <- constant_indices(1999L, 2010L)
  pools <- build_large_pools(expanded, info, idx, p, list())
  # Transitionen: 2000->2001 (dev 1 < M=2) regular; 2001->2002 (dev 2,
  # Tail-Zahlung in dev 3, j=1) und 2002->2003 (dev 3, j=2) tail.
  expect_equal(pools$n_regular, 1L)
  expect_equal(pools$n_tail, 2L)
  expect_equal(length(pools$tail), 1L)
  # Alle Reserven liegen in Klasse 2 (>= 1, < 200001).
  tail2 <- pools$tail[["2"]]
  expect_false(is.null(tail2))
  zvals <- sort(tail2$z_m1)
  # j=1: Faktor 1 -> 20; j=2: Faktor (5-2)/(5-2-2+1)=3/2 -> 30*1.5=45
  expect_equal(zvals, c(20, 45), tolerance = 1e-12)
})

test_that("Tail-Sampling skaliert linear auf das jeweilige Nachlaufjahr", {
  pools <- list(
    regular = list(),
    tail = list("2" = data.frame(
      z_m1 = 100, rk_next = 2L, annuity_key = "k1",
      stringsAsFactors = FALSE)),
    M = 2L, T = 5L, n_regular = 0L, n_tail = 1L)
  # M = 2 (start_of_tail = 3), T = 5, T-M = 3.
  set.seed(1)
  d_m <- draw_pool_observation(pools, dev = 2L, rk = 2L, T_end = 5L)
  expect_equal(d_m$pay_idx, 100)              # j = 1 -> Faktor 1
  set.seed(1)
  d_3 <- draw_pool_observation(pools, dev = 3L, rk = 2L, T_end = 5L)
  expect_equal(d_3$pay_idx, 100 * 2 / 3)      # j = 2 -> 2/3
  set.seed(1)
  d_4 <- draw_pool_observation(pools, dev = 4L, rk = 2L, T_end = 5L)
  expect_equal(d_4$pay_idx, 100 * 1 / 3)      # j = 3 -> 1/3
  expect_equal(d_m$rk_next, 2L)
  expect_equal(d_m$annuity_key, "k1")
})

test_that("Regelpool wird gezogen und Ausreisser werden ausgeschlossen", {
  expanded <- data.frame(
    Claim_id = rep("L1", 3),
    Origin_year = rep(2000L, 3),
    Calendar_year = 2000:2002,
    Cl_payment_idx = c(0, 10, 5000),
    reserve_idx = c(450, 300, 0),
    stringsAsFactors = FALSE
  )
  info <- data.frame(Claim_id = "L1", Origin_year = 2000L, t0 = 2000L,
                     is_large = TRUE, segment = "Groß",
                     stringsAsFactors = FALSE)
  idx <- constant_indices(1999L, 2010L)
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2002L,
                      start_of_tail = 5L, end_of_tail = 10L,
                      years_for_pools = 2001:2002,
                      lower_outlier_limit = 0, upper_outlier_limit = 1000)
  pools <- build_large_pools(expanded, info, idx, p, list())
  expect_equal(pools$n_regular, 1L)
  set.seed(1)
  d <- draw_pool_observation(pools, dev = 1L, rk = 2L, T_end = 10L)
  expect_equal(d$pay_idx, 10)
  expect_equal(d$rk_next, 2L)
  expect_false(d$missing)
})
