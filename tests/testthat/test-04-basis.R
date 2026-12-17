test_that("Basis-Chain-Ladder berechnet Faktoren und projiziert Folgejahre", {
  expanded <- data.frame(
    Claim_id = paste0("C", 1:6),
    Origin_year = c(2000L, 2000L, 2000L, 2001L, 2001L, 2002L),
    Calendar_year = c(2000L, 2001L, 2002L, 2001L, 2002L, 2002L),
    Cl_payment_idx = c(100, 50, 25, 200, 100, 300),
    is_basis_payment = TRUE,
    stringsAsFactors = FALSE
  )
  info <- data.frame(
    Claim_id = c("C1", "C4", "C6"),
    Origin_year = c(2000L, 2001L, 2002L),
    segment = "Basis",
    cl_reserve_2023 = c(0, 100, 50),
    stringsAsFactors = FALSE
  )
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2002L)
  idx <- constant_indices(1999L, 2010L)
  tri <- build_basis_triangle(expanded, info, idx, p)
  expect_equal(tri$factors, c(1.5, 175 / 150), tolerance = 1e-12)
  expect_equal(tri$increments_proj[2, 3], 50, tolerance = 1e-12)
  expect_equal(unname(tri$increments_proj[3, 2:3]), c(150, 75),
               tolerance = 1e-12)

  proj <- project_basis_claims(tri, info, idx, p)
  expect_true(all(c("Origin_year", "Calendar_year", "bekannt",
                    "Art", "Segment", "betrag_index") %in% names(proj)))
  expect_true(all(proj$Segment == "Basis"))
  expect_true(all(proj$Art == "Schaden"))
  expect_true(all(proj$Calendar_year > 2002L))
  s <- aggregate(betrag_index ~ Origin_year + bekannt, data = proj, FUN = sum)
  r2001 <- s[s$Origin_year == 2001L, ]
  expect_equal(sum(r2001$betrag_index), 50, tolerance = 1e-9)
  expect_equal(r2001$betrag_index[r2001$bekannt == "bekannt"], 50,
               tolerance = 1e-9)
  r2002 <- s[s$Origin_year == 2002L, ]
  expect_equal(r2002$betrag_index[r2002$bekannt == "bekannt"], 50,
               tolerance = 1e-9)
  expect_equal(r2002$betrag_index[r2002$bekannt == "unbekannt"], 175,
               tolerance = 1e-9)
})

test_that("Leeres Basis-Dreieck liefert keine Cashflows", {
  expanded <- data.frame(
    Claim_id = "C1", Origin_year = 2000L, Calendar_year = 2000L,
    Cl_payment_idx = 0, is_basis_payment = TRUE, stringsAsFactors = FALSE)
  info <- data.frame(Claim_id = "C1", Origin_year = 2000L,
                     segment = "Basis", cl_reserve_2023 = 0,
                     stringsAsFactors = FALSE)
  p <- test_parameter(first_orig_year = 2000L, last_orig_year = 2000L)
  idx <- constant_indices(1999L, 2005L)
  tri <- build_basis_triangle(expanded, info, idx, p)
  expect_equal(length(tri$origin_years), 1L)
  proj <- project_basis_claims(tri, info, idx, p)
  expect_equal(nrow(proj), 0L)
})
