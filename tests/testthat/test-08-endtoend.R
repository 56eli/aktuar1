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
  # Brutto - zediert = netto je Zeile (auf gerundete Cent).
  m <- merge(res1$brutto, res1$zediert, by = names(res1$brutto)[1:5],
             suffixes = c("_b", "_z"))
  m <- merge(m, res1$netto, by = names(res1$brutto)[1:5])
  expect_equal(m$Betrag, m$Betrag_b - m$Betrag_z, tolerance = 0.03)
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
