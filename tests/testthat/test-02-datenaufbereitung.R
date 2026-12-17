test_that("Fehlende Jahre werden mit Zahlung 0 und fortgeschriebener Reserve gefuellt", {
  claims <- data.frame(
    Claim_id = c("A", "A", "A", "B"),
    Origin_year = c(2000L, 2000L, 2000L, 2001L),
    Calendar_year = c(2000L, 2001L, 2003L, 2002L),
    Cl_payment_cal = c(10, 0, 0, 100),
    Cl_reserve = c(50, 40, 30, 0),
    An_payment_cal = c(0, 0, 0, 0),
    An_reserve = c(0, 0, 0, 0),
    stringsAsFactors = FALSE
  )
  ex <- expand_claim_years(claims, valuation_year = 2004L)
  a <- ex[ex$Claim_id == "A", ]
  expect_equal(a$Calendar_year, 2000:2004)
  expect_equal(a$Cl_payment_cal, c(10, 0, 0, 0, 0))
  expect_equal(a$Cl_reserve, c(50, 40, 40, 30, 30))
  b <- ex[ex$Claim_id == "B", ]
  expect_equal(b$Calendar_year, 2002L)
  expect_equal(b$Cl_reserve, 0)
})

test_that("Methode 3 ordnet die Zahlung im Jahr des Grosswerdens dem Grossschaden zu", {
  idx <- constant_indices(1999L, 2010L)
  claims <- data.frame(
    Claim_id = c("L", "L", "L", "B", "B"),
    Origin_year = c(2000L, 2000L, 2000L, 2000L, 2000L),
    Calendar_year = c(2000L, 2001L, 2002L, 2000L, 2001L),
    Cl_payment_cal = c(10, 50, 20, 10, 10),
    Cl_reserve = c(90, 400, 100, 20, 0),
    An_payment_cal = c(0, 0, 0, 0, 0),
    An_reserve = c(0, 0, 0, 0, 0),
    stringsAsFactors = FALSE
  )
  p <- test_parameter(threshold = 400, first_orig_year = 2000L,
                      last_orig_year = 2000L, reserve_classes = c(1, 100, 300, 1000))
  pr <- prepare_claims(claims, idx, p)
  info <- pr$info
  l <- info[info$Claim_id == "L", ]
  b <- info[info$Claim_id == "B", ]
  expect_true(l$is_large)
  expect_equal(l$t0, 2001L)
  expect_equal(l$dev_large_2023, 2002L - 2001L + 1L)
  expect_false(b$is_large)
  expect_equal(b$segment, "Basis")
  ex <- add_basis_payment_flags(pr$claims, info)
  lrows <- ex[ex$Claim_id == "L", ]
  expect_equal(lrows$is_basis_payment, c(TRUE, FALSE, FALSE))
  expect_equal(lrows$Segment_claim, rep("Groß", 3))
})

test_that("Sonderschaden-Kennzeichnung folgt Parameter bzw. ist standardmaessig leer", {
  idx <- constant_indices(1999L, 2005L)
  claims <- data.frame(
    Claim_id = c("A", "A"),
    Origin_year = c(2000L, 2000L),
    Calendar_year = c(2000L, 2001L),
    Cl_payment_cal = c(10, 20),
    Cl_reserve = c(500, 500),
    An_payment_cal = c(0, 0),
    An_reserve = c(0, 0),
    stringsAsFactors = FALSE
  )
  p0 <- test_parameter(threshold = 400, first_orig_year = 2000L,
                       last_orig_year = 2000L)
  expect_equal(sum(prepare_claims(claims, idx, p0)$info$is_sonder), 0L)
  p1 <- test_parameter(threshold = 400, first_orig_year = 2000L,
                       last_orig_year = 2000L, upper_outlier_limit = 400)
  expect_equal(prepare_claims(claims, idx, p1)$info$segment, "Sonder")
})
