test_that("Mortalitaetstafel, Altersverschiebung und Geschlechtsnormierung funktionieren", {
  mortality <- data.frame(
    Gender = rep(c("m", "f"), each = 122L),
    Age = rep(-10:111, 2L),
    Probability = rep(seq(0.001, by = 0.008, length.out = 122L), 2L)
  )
  age_shift <- data.frame(
    Gender = rep(c("m", "f"), each = 2L),
    Birth_year = rep(c(1950L, 2000L), 2L),
    Age_shift = rep(c(2L, -1L), 2L)
  )
  mort <- prepare_mortality(mortality, age_shift)
  expect_equal(normalize_gender(c("w", "f", "m")), c("f", "f", "m"))
  expect_gt(death_prob_at(mort, "m", 1950L, 2023L),
            death_prob_at(mort, "m", 1950L, 2000L))
  expect_equal(age_shift_at(mort, "w", 1950L), 2)
  expect_equal(age_shift_at(mort, "f", 2000L), -1)
  # Klemmen ausserhalb des Tabellenalters auf das Randalter.
  expect_equal(death_prob_at(mort, "m", 1900L, 2200L),
               unname(mort$prob_m[as.character(mort$max_age)]))
})

test_that("Deterministische Rentenzahlung nutzt Ueberlebenswahrscheinlichkeiten", {
  mortality <- data.frame(
    Gender = rep(c("m", "f"), each = 122L),
    Age = rep(-10:111, 2L),
    Probability = rep(c(rep(0.2, 122L), rep(0.2, 122L)))
  )
  mortality$Probability[mortality$Gender == "m"] <- 0.2
  mortality$Probability[mortality$Gender == "f"] <- 0.2
  age_shift <- data.frame(Gender = c("m", "f"),
                          Birth_year = c(1950L, 1950L),
                          Age_shift = c(0L, 0L))
  mort <- prepare_mortality(mortality, age_shift)
  idx <- constant_indices(2000L, 2200L)
  contract <- list(start_year = 2024L, end_year = 2026L,
                   birth_year = 1950L, gender = "m",
                   base_payment = 100, base_year = 2023L,
                   dynamic = 0, recognition_year = 2023L,
                   alive_from = 2024L)
  flow <- annuity_flow_deterministic(contract, idx, mort, 2024L)
  expect_equal(flow$Calendar_year, 2024:2026)
  expect_equal(flow$Betrag, c(100, 80, 64), tolerance = 1e-12)
})

test_that("Stochastisches Todesjahr zahlt bis einschliesslich Todesjahr", {
  mortality <- data.frame(
    Gender = rep(c("m", "f"), each = 122L),
    Age = rep(-10:111, 2L),
    Probability = rep(0.1, 244L)
  )
  mortality$Probability[mortality$Gender == "m" & mortality$Age >= 70] <- 1
  age_shift <- data.frame(Gender = c("m", "f"),
                          Birth_year = c(1950L, 1950L),
                          Age_shift = c(0L, 0L))
  mort <- prepare_mortality(mortality, age_shift)
  idx <- constant_indices(2000L, 2200L)
  contract <- list(start_year = 2024L, end_year = 0L,
                   birth_year = 1950L, gender = "m",
                   base_payment = 100, base_year = 2023L,
                   dynamic = 0, recognition_year = 2023L,
                   alive_from = 2024L)
  set.seed(1)
  flow <- annuity_flow_stochastic(contract, idx, mort, 2024L)
  expect_equal(nrow(flow), 1L)
  expect_equal(flow$Calendar_year, 2024L)
  expect_equal(flow$Betrag, 100)
  contract2 <- contract
  contract2$birth_year <- 1950L
  mortality$Probability[mortality$Gender == "m" & mortality$Age >= 75] <- 1
  mortality$Probability[mortality$Gender == "m" & mortality$Age < 75] <- 0.0
  mort2 <- prepare_mortality(mortality, age_shift)
  set.seed(1)
  flow2 <- annuity_flow_stochastic(contract2, idx, mort2, 2024L)
  expect_equal(flow2$Calendar_year, 2024:2025)
  expect_true(all(flow2$Betrag == 100))
})

test_that("Rentencharakteristik wird bei spaeterer Anerkennung konsistent verschoben", {
  row <- data.frame(Claim_id = "C", Annuity_id = "1", Origin_year = 2000L,
                    Calendar_year = 2010L, Entering_year = 2010L,
                    Annuity_start = 2012L, Annuity_end = 2020L,
                    Birth_year = 1950L, Gender = "w",
                    Annual_payment = 1000, Dynamic = 0,
                    stringsAsFactors = FALSE)
  c1 <- contract_from_pool_row(row, recognition_year = 2030L)
  expect_equal(c1$birth_year, 2030L - (2010L - 1950L))
  expect_equal(c1$start_year, 2032L)
  expect_equal(c1$end_year, 2040L)
  expect_equal(c1$base_year, 2010L)
})
