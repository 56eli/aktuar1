vertrag <- function(typ = "FIC", marge = 0, P = 1000, L = 5000, quote = 0)
  data.frame(Origin_year = 2000L, Priority = P, Limit = L, Base_year = 2000L, Margin_type = typ, Margin = marge,
             Quota_share = quote, stringsAsFactors = FALSE)
ire_mit <- function(g2001) c("2000" = 1, "2001" = g2001, "2002" = g2001)

test_that("FIC ohne Indexveränderung ist ein Layer L xs P auf der kumulierten Zahlung", {
  x <- xl_entlastung(c(2000L, 2001L, 2002L), c(800, 1500, 9000), vertrag(), ire_mit(1))
  # kumuliert 800, 2300, 11300 -> Deckung 0, 1300, 5000
  expect_equal(unname(x), c(0, 1300, 3700))
})

test_that("Stabilisierungsfaktor: Zahlung in einem Jahr mit g = 2 verdoppelt Priorität und Haftstrecke", {
  x <- xl_entlastung(2001L, 3000, vertrag(), ire_mit(2))
  expect_equal(unname(x), 1000) # P = 2000
  x <- xl_entlastung(2001L, 30000, vertrag(), ire_mit(2))
  expect_equal(unname(x), 10000) # L = 10000
})

test_that("SIC: unter der Franchise wie ohne Index, darüber voller Index", {
  expect_equal(unname(xl_entlastung(2001L, 3000, vertrag("SIC", 0.3), ire_mit(1.2))), 2000)
  expect_equal(unname(xl_entlastung(2001L, 3000, vertrag("SIC", 0.3), ire_mit(2))), 1000)
})

test_that("APK: Index um die Marge gekürzt, nie unter 1", {
  expect_equal(unname(xl_entlastung(2001L, 2800, vertrag("APK", 0.1), ire_mit(1.5))), 1400) # g = 1.4
  expect_equal(unname(xl_entlastung(2001L, 3000, vertrag("APK", 0.1), ire_mit(1.05))), 2000) # g = 1
})

test_that("Ohne Exzedent (none oder Priorität 0) keine Entlastung", {
  expect_equal(unname(xl_entlastung(2001L, 9000, vertrag("none"), ire_mit(1))), 0)
  expect_equal(unname(xl_entlastung(2001L, 9000, vertrag(P = 0), ire_mit(1))), 0)
})

test_that("Quote vor Exzedent; Vergangenheit zählt zur Priorität, Entlastung nur künftig, Aufteilung nach Art", {
  fl <- data.frame(Anfalljahr = 2000L, Jahr = c(2024L, 2024L), Betrag = c(3000, 1000), id = "C@1",
                   Claim_id = "C", Status = "bekannt", Art = c("Schaden", "Rente"), Segment = "Groß", w = 1,
                   stringsAsFactors = FALSE)
  historie <- data.frame(Claim_id = "C", Jahr = 2020L, Betrag = 1000)
  ire <- setNames(rep(1, 25), 2000:2024)
  z <- rueckversichere(fl, historie, vertrag(quote = 0.5, L = 1e6), ire, 2023L)
  q <- z[z$Vertrag == "Quote", ]; x <- z[z$Vertrag == "XL", ]
  expect_equal(sum(q$Betrag), 2000)
  # Selbstbehalt nach Quote: 500 (2020) + 2000 (2024) = 2500 kumuliert, P = 1000 -> 1500, alles 2024
  expect_equal(sum(x$Betrag), 1500)
  expect_equal(x$Betrag[x$Art == "Schaden"], 1125)
  expect_true(all(x$Jahr > 2023))
})
