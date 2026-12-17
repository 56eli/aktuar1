test_that("Quote und Schadenexzedent werden korrekt berechnet", {
  ledger <- data.frame(
    Claim_id = c("C1", "C1"),
    Origin_year = c(2000L, 2000L),
    Calendar_year = c(2024L, 2025L),
    bekannt = "bekannt", Art = "Schaden", Segment = "Groß",
    betrag_index = c(120, 100), stringsAsFactors = FALSE)
  re <- data.frame(
    Origin_year = 2000L, Priority = 100, Limit = 100, Base_year = 2000,
    Margin_type = "none", Margin = 0, Quota_share = 0.5,
    stringsAsFactors = FALSE)
  idx <- constant_indices(1999L, 2030L)
  p <- test_parameter(use_reinsurance = TRUE)
  out <- apply_reinsurance(ledger, re, idx, p)
  # Jahr 2024: Quote 60; retained kumuliert 60 < Prioritaet 100 -> kein XL.
  expect_equal(out$Betrag_brutto[1], 120)
  expect_equal(out$Betrag_zediert[1], 60)
  expect_equal(out$Betrag_netto[1], 60)
  # Jahr 2025: Quote 50; retained kumuliert 110 -> Excess 10 -> XL 10.
  expect_equal(out$Betrag_zediert[2], 60)
  expect_equal(out$Betrag_netto[2], 40)
  expect_equal(out$Betrag_netto, out$Betrag_brutto - out$Betrag_zediert)
})

test_that("Indexklausel erhoeht die Prioritaet und verhindert den Exzedenten", {
  ledger <- data.frame(
    Claim_id = "C1", Origin_year = 2000L, Calendar_year = 2025L,
    bekannt = "bekannt", Art = "Schaden", Segment = "Groß",
    betrag_index = 100, stringsAsFactors = FALSE)
  re <- data.frame(
    Origin_year = 2000L, Priority = 100, Limit = 100, Base_year = 2024,
    Margin_type = "none", Margin = 0, Quota_share = 0.5,
    stringsAsFactors = FALSE)
  idx <- constant_indices(1999L, 2030L)
  idx$Transition_factor_re[idx$Calendar_year == 2024] <- 1
  idx$Transition_factor_re[idx$Calendar_year == 2025] <- 2
  p <- test_parameter(use_reinsurance = TRUE)
  out <- apply_reinsurance(ledger, re, idx, p)
  # Prioritaet 2025 = 100 * 2 / 1 = 200; retained kumuliert 50 -> kein XL.
  expect_equal(out$Betrag_zediert, 50)
  expect_equal(out$Betrag_netto, 50)
})

test_that("Basisschaeden erhalten nur die Quote, keine XL-Abbildung", {
  ledger <- data.frame(
    Claim_id = NA_character_, Origin_year = 2000L, Calendar_year = 2024L,
    bekannt = "bekannt", Art = "Schaden", Segment = "Basis",
    betrag_index = 1000, stringsAsFactors = FALSE)
  re <- data.frame(
    Origin_year = 2000L, Priority = 100, Limit = 100, Base_year = 2000,
    Margin_type = "none", Margin = 0, Quota_share = 0.2,
    stringsAsFactors = FALSE)
  idx <- constant_indices(1999L, 2030L)
  p <- test_parameter(use_reinsurance = TRUE)
  out <- apply_reinsurance(ledger, re, idx, p)
  expect_equal(out$Betrag_zediert, 200)
  expect_equal(out$Betrag_netto, 800)
})

test_that("Ohne Rueckversicherung bleibt brutto gleich netto", {
  ledger <- data.frame(
    Claim_id = "C1", Origin_year = 2000L, Calendar_year = 2024L,
    bekannt = "bekannt", Art = "Schaden", Segment = "Groß",
    betrag_index = 100, stringsAsFactors = FALSE)
  re <- data.frame(
    Origin_year = 2000L, Priority = 100, Limit = 100, Base_year = 2000,
    Margin_type = "none", Margin = 0, Quota_share = 0.5,
    stringsAsFactors = FALSE)
  idx <- constant_indices(1999L, 2030L)
  out <- apply_reinsurance(ledger, re, idx,
                           test_parameter(use_reinsurance = FALSE))
  expect_equal(out$Betrag_zediert, 0)
  expect_equal(out$Betrag_netto, out$Betrag_brutto)
})
