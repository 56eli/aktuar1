test_that("Indexreihe wird auf das Indexjahr normiert und fortgeschrieben", {
  hist <- data.frame(
    Calendar_year = 2000:2002,
    Index_gross = c(0.10, 0.20, 0.30),
    Index_re = c(0.05, 0.05, 0.05)
  )
  p <- test_parameter(index_year = 2001L, index_gross_future = 0.03,
                      index_re_future = 0.02, end_of_tail = 2L,
                      last_orig_year = 2002L, first_orig_year = 2000L)
  ix <- build_indices(hist, p, max_year = 2004L)
  t2000 <- ix$Transition_factor_gross[ix$Calendar_year == 2000]
  t2001 <- ix$Transition_factor_gross[ix$Calendar_year == 2001]
  t2002 <- ix$Transition_factor_gross[ix$Calendar_year == 2002]
  expect_equal(t2001, 1)
  expect_equal(t2000, 1 / 1.20)
  expect_equal(t2002, 1.30)
  expect_equal(ix$Transition_factor_gross[ix$Calendar_year == 2003], 1.30 * 1.03)
  expect_equal(ix$Transition_factor_re[ix$Calendar_year == 2002], 1.05)
  expect_equal(ix$Transition_factor_re[ix$Calendar_year == 2003], 1.05 * 1.02)
})

test_that("Indexierung und Rueckindexierung sind invers", {
  hist <- data.frame(Calendar_year = 2000:2002,
                     Index_gross = c(0.01, 0.02, 0.03),
                     Index_re = c(0.01, 0.02, 0.03))
  p <- test_parameter(index_year = 2001L, first_orig_year = 2000L,
                      last_orig_year = 2002L, end_of_tail = 1L)
  ix <- build_indices(hist, p, max_year = 2002L)
  x <- index_amount(1234.5, 2002, ix)
  expect_equal(deindex_amount(x, 2002, ix), 1234.5, tolerance = 1e-12)
  expect_equal(index_amount(100, 2001, ix), 100)
})

test_that("Reserveklassen ordnen Reserve 0 der Klasse 1 zu", {
  rc <- c(1, 200001, 400001, 700001, 1400001)
  expect_equal(reserve_class(c(0, 0.5, 1, 200000, 200001, 400000,
                               700000, 1400000, 1400001, 9999999), rc),
               c(1L, 1L, 2L, 2L, 3L, 3L, 4L, 5L, 6L, 6L))
})

test_that("Gebaute Indexreihe stimmt mit indices_xmpl ueberein", {
  hist <- load_rda_object(file.path(repo_root, "daten",
                                    "historic_indices_xmpl.rda"),
                          "historic_indices_xmpl")
  ref <- load_rda_object(file.path(repo_root, "daten", "indices_xmpl.rda"),
                         "indices_xmpl")
  p <- load_parameter(file.path(repo_root, "parameter", "parameter.R"))
  ix <- build_indices(hist, p, max_year = max(ref$Calendar_year))
  m <- merge(ix, ref, by = "Calendar_year")
  expect_equal(nrow(m), nrow(ref))
  ref_tf <- m[[grep("^Transition_factor(\\.y)?$", names(m))[1L]]]
  expect_equal(m$Transition_factor_gross, ref_tf, tolerance = 1e-12)
  expect_true(max(abs(m$Transition_factor_gross - ref_tf)) < 1e-10)
})
