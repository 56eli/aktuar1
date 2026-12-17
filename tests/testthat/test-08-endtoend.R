test_that("Einstiegssimulation liefert das geforderte Langformat reproduzierbar", {
  inp <- minimal_inputs()
  res1 <- run_simulation(inputs = inp, save_output = FALSE)
  expect_equal(names(res1$brutto),
               c("Anfalljahr", "Kalenderjahr_der_Zahlung",
                 "bekannt_unbekannt", "Schaden_Rente", "Segment", "Betrag"))
  expect_equal(names(res1$zediert), names(res1$brutto))
  expect_equal(names(res1$netto), names(res1$brutto))
  expect_true(nrow(res1$brutto) > 0L)
  expect_true(all(res1$brutto$Segment %in% c("Basis", "Groß", "Sonder")))
  expect_true(all(res1$brutto$bekannt_unbekannt %in%
                    c("bekannt", "unbekannt")))
  expect_true(all(res1$brutto$Schaden_Rente %in% c("Schaden", "Rente")))
  expect_true(all(res1$brutto$Kalenderjahr_der_Zahlung > 2023L))
  expect_true(all(res1$brutto$Anfalljahr >= 1989L &
                    res1$brutto$Anfalljahr <= 2023L))
  # Reproduzierbarkeit mit festem Seed.
  res2 <- run_simulation(inputs = inp, save_output = FALSE)
  expect_equal(res1$brutto, res2$brutto)
  expect_equal(res1$zediert, res2$zediert)
  # Alle Sichten haben dieselbe Schluesselmenge (auch Zeilen mit gerundetem
  # Betrag 0.00 werden nicht verworfen), daher genuegt ein vollstaendiger Join.
  keys <- names(res1$brutto)[1:5]
  expect_equal(nrow(res1$zediert), nrow(res1$brutto))
  expect_equal(nrow(res1$netto), nrow(res1$brutto))
  b <- res1$brutto; names(b)[names(b) == "Betrag"] <- "Betrag_b"
  z <- res1$zediert; names(z)[names(z) == "Betrag"] <- "Betrag_z"
  n <- res1$netto; names(n)[names(n) == "Betrag"] <- "Betrag_n"
  m <- merge(merge(b, z, by = keys, all = TRUE), n, by = keys, all = TRUE)
  expect_false(anyNA(m$Betrag_b) || anyNA(m$Betrag_z) ||
                 anyNA(m$Betrag_n))
  expect_equal(m$Betrag_n, m$Betrag_b - m$Betrag_z, tolerance = 0.03)
})

test_that("n Pfade werden deterministisch gemittelt und aendern das Ergebnis", {
  inp1 <- minimal_inputs(test_parameter(n = 1L, seed = 42L))
  res1 <- run_simulation(inputs = inp1, save_output = FALSE)
  inp2 <- minimal_inputs(test_parameter(n = 2L, seed = 42L))
  res2 <- run_simulation(inputs = inp2, save_output = FALSE)
  expect_equal(res1$n_paths, 1L)
  expect_equal(res2$n_paths, 2L)
  expect_false(isTRUE(all.equal(res1$brutto, res2$brutto)))
  expect_false(isTRUE(all.equal(sum(res1$brutto$Betrag),
                                sum(res2$brutto$Betrag))))
  res2b <- run_simulation(inputs = inp2, save_output = FALSE)
  expect_equal(res2$brutto, res2b$brutto)
  expect_equal(res2$zediert, res2b$zediert)
  expect_equal(res2$netto, res2b$netto)
})

test_that("aggregate_cashflow_view behaelt Zeilen mit Betrag 0.00", {
  ledger <- data.frame(
    Claim_id = "C1", Origin_year = 2000L, Calendar_year = 2024L,
    bekannt = "bekannt", Art = "Schaden", Segment = "Groß",
    Betrag_brutto = 0, Betrag_zediert = 0, Betrag_netto = 0,
    stringsAsFactors = FALSE)
  v <- aggregate_cashflow_view(ledger, "Betrag_zediert")
  expect_equal(nrow(v), 1L)
  expect_equal(v$Betrag, 0)
})

test_that("Ausgabedateien werden mit korrekten Spalten geschrieben", {
  inp <- minimal_inputs()
  td <- tempfile("ergebnisse-test-")
  dir.create(td)
  res <- run_simulation(inputs = inp, output_dir = td, save_output = TRUE)
  expect_true(file.exists(file.path(td, "cashflows_brutto.csv")))
  expect_true(file.exists(file.path(td, "cashflows_zediert.csv")))
  expect_true(file.exists(file.path(td, "cashflows_netto.csv")))
  expect_true(file.exists(file.path(td, "zusammenfassung.csv")))
  b <- read.csv(file.path(td, "cashflows_brutto.csv"),
                check.names = FALSE, stringsAsFactors = FALSE)
  expect_equal(names(b),
               c("Anfalljahr", "Kalenderjahr_der_Zahlung",
                 "bekannt_unbekannt", "Schaden_Rente", "Segment", "Betrag"))
  expect_equal(nrow(b), nrow(res$brutto))
  unlink(td, recursive = TRUE)
})

test_that("End-to-End-XL nutzt die Vorzahlungshistorie aus run_simulation", {
  inp <- minimal_inputs(test_parameter(
    n = 1L, seed = 42L, threshold = 100,
    first_orig_year = 2000L, last_orig_year = 2023L,
    index_gross_future = 0, index_re_future = 0,
    start_of_tail = 17L, end_of_tail = 50L,
    years_for_pools = 2014:2023, years_for_ibnr_pools = 2023:2023,
    use_annuities = FALSE, use_reinsurance = TRUE))
  inp$historic_indices <- data.frame(
    Calendar_year = 1990:2023, Index_gross = 0, Index_re = 0)
  inp$claims <- data.frame(
    Claim_id = c("Target", "Target", "Donor", "Donor"),
    Origin_year = c(2020L, 2020L, 2021L, 2021L),
    Calendar_year = c(2023L, 2023L, 2022L, 2023L),
    Cl_payment_cal = c(120, 0, 0, 10),
    Cl_reserve = c(10, 0, 100, 0),
    An_payment_cal = c(0, 0, 0, 0),
    An_reserve = c(0, 0, 0, 0),
    stringsAsFactors = FALSE)
  inp$reinsurance <- data.frame(
    Origin_year = 2000:2023, Priority = 100, Limit = 100, Base_year = 2000,
    Margin_type = "none", Margin = 0, Quota_share = 0.2,
    stringsAsFactors = FALSE)
  inp$exposure <- data.frame(Origin_year = 2000:2023, Exposure = 0)
  res <- run_simulation(inputs = inp, save_output = FALSE)
  # Zielschaden: Vorzahlung 120 -> nach Quote 0,2 retained 96 < Prioritaet 100.
  # Kuenftige Zahlung 10 -> retained 104 -> XL 4; Quote 2 -> zediert 6.
  expect_equal(res$brutto$Betrag, 10)
  expect_equal(res$zediert$Betrag, 6)
  expect_equal(res$netto$Betrag, 4)
})
