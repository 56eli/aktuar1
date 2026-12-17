test_that("Indexfaktoren stimmen mit indices_xmpl$Transition_factor überein", {
  e <- lade_eingaben(wurzel); p <- e$parameter
  tf <- index_faktoren(e$historic_indices_xmpl, p$index_year, p$index_gross_future)
  ix <- e$indices_xmpl
  expect_equal(unname(tf[as.character(ix$Calendar_year)]), ix$Transition_factor, tolerance = 1e-10)
  expect_equal(unname(tf["2022"]), 1)
  expect_equal(unname(tf["2030"] / tf["2029"]), 1.03)
})

test_that("Reserveklassen: 0 geschlossen, Untergrenzen eingeschlossen", {
  expect_equal(reserveklasse(c(0, 1, 200000, 200001, 1400001, 5e6), p_test$reserve_classes), c(0, 1, 1, 2, 5, 5))
})

test_that("L ist das erste Jahr mit Aufwand über der Schwelle; Methode 3 gibt die Zahlung in L dem Großteil", {
  d <- schaden("A", 2010L, 2010:2013, c(100000, 300000, 50000, 0), c(150000, 100000, 50000, 0))
  d <- bereite_schaeden(d, tf_eins, 400000)
  st <- schadenstamm(d, 3L)
  expect_equal(st$L, 2011L) # 2010: 250000; 2011: 400000 + 100000 = 500000
  d <- teile_basis_gross(d, st)
  expect_equal(d$gross_teil, c(FALSE, TRUE, TRUE, TRUE))
  expect_equal(d$aj_gross, c(NA, 1L, 2L, 3L))
  # Historie beginnt nach dem Anfalljahr und ist im ersten Jahr schon groß: L geschätzt (3.2.7)
  e <- bereite_schaeden(rbind(schaden("C", 2000L, 2010:2011, c(5e5, 0), c(1e5, 0)), schaden("D", 2010L, 2010:2011, 0, 0)), tf_eins, 4e5)
  s2 <- schadenstamm(e, 3L)
  expect_equal(s2["C", "L"], 2002L); expect_true(s2["C", "L_geschaetzt"])
  expect_equal(schadenstamm(e[e$Claim_id == "C", ], 30L)$L, 2010L) # gekappt aufs erste beobachtete Jahr
  expect_true(is.na(schadenstamm(bereite_schaeden(schaden("B", 2010L, 2010L, 1000, 0), tf_eins, 4e5), 3L)$L))
})

test_that("Nachlauffaktor: Hin- und Rückskalierung ist die Identität, letztes Jahr T bekommt 1/(T-M)", {
  M <- 16L; T <- 50L; j <- 1:(T - M)
  z <- 1000 * nachlauf_faktor(j, M, T)
  expect_equal(z / nachlauf_faktor(j, M, T), rep(1000, length(j)))
  expect_equal(nachlauf_faktor(1, M, T), 1)
  expect_equal(nachlauf_faktor(T - M, M, T), 1 / (T - M))
})

test_that("Pool-Aufbau: Übergänge nur zwischen Folgejahren, Wegfall schließt mit Zahlung 0", {
  d <- rbind(schaden("A", 2010L, c(2010:2012, 2014), c(500000, 20000, 30000, 0), c(300000, 100000, 0, 0)),
             schaden("B", 2010L, 2010:2011, c(500000, 10000), c(300000, 250000)),
             schaden("C", 2010L, 2010:2015, rep(0, 6), rep(0, 6))) # C: Basis, bis 2015 = letztes Datenjahr
  d <- teile_basis_gross(bereite_schaeden(d, tf_eins, 4e5), st <- schadenstamm(bereite_schaeden(d, tf_eins, 4e5), 3L))
  o <- baue_pool_beobachtungen(d, st, p_test, data.frame(Claim_id = character(), Entering_year = integer()), TRUE)
  a <- o[o$Claim_id == "A", ]
  expect_equal(a$jahr, c(2011L, 2012L, 2015L)) # Lücke 2012 -> 2014: kein Übergang; 2014 letzte Zeile -> 2015 geschlossen
  expect_equal(a$pay_i, c(20000, 30000, 0))
  expect_equal(a$k, c(2, 1, 0))
  b <- o[o$Claim_id == "B", ]
  expect_equal(b$jahr, c(2011L, 2012L)); expect_equal(b$neu_kl, c(2L, 0L)); expect_equal(b$pay_i, c(10000, 0))
  o2 <- baue_pool_beobachtungen(d, st, p_test, data.frame(Claim_id = character(), Entering_year = integer()), FALSE)
  expect_equal(nrow(o2), 3L)
})

test_that("Ein Pool mit einer Zeile ergibt einen deterministischen Pfad", {
  obs <- data.frame(Claim_id = "A", jahr = 2020L, i = 1L, k = 1L, res_i = 1, pay_i = 100, neu_kl = 1L,
                    pay_pool = 100, schluessel = "1_1", stringsAsFactors = FALSE)
  obs$renten <- list(integer())
  pi <- baue_pool_index(obs, list(start_of_tail = 4L, end_of_tail = 6L, reserve_classes = c(1, 10)))
  s <- simuliere_pfade(data.frame(Anfalljahr = 2020L, i = 1L, k = 1L, y = 2023L), pi, tf_eins, NULL)$zahlungen
  # M = 3: i = 1, 2 voll; i = 3, 4, 5 Nachlauf mit (T-M-j+1)/(T-M), j = 1, 2, 3
  expect_equal(s$Jahr, 2024:2028)
  expect_equal(s$Betrag, c(100, 100, 100, 200 / 3, 100 / 3))
})

test_that("q = 1: genau eine Rentenzahlung (Sterbejahr wird gezahlt)", {
  tafel <- sterbetafel(data.frame(Age = 0:121, Gender = rep(c("m", "f"), each = 122), Probability = 1),
                       data.frame(Birth_year = 1950L, Gender = c("m", "f"), Age_shift = 0))
  r <- data.frame(Anfalljahr = 2010L, ab = 2024L, start = 2000L, ende = 0L, geburt = 1950L, geschlecht = "w",
                  jahresrente = 1200, stringsAsFactors = FALSE)
  set.seed(1)
  expect_equal(renten_cashflow(r, tafel, TRUE)$Jahr, 2024L)
  expect_equal(renten_cashflow(r, tafel, FALSE)$Betrag, 1200)
})

test_that("Chain-Ladder-Faktoren auf einem kleinen Dreieck", {
  C <- matrix(c(100, 150, 165, 200, 300, 0, 400, 0, 0), 3, byrow = TRUE)
  beob <- C > 0
  expect_equal(cl_faktoren(C, beob), c(450 / 300, 165 / 150))
})

test_that("runde_anzahl ist ganzzahlig und erwartungstreu", {
  set.seed(7)
  x <- replicate(20000, runde_anzahl(2.3))
  expect_true(all(x %in% c(2L, 3L)))
  expect_equal(mean(x), 2.3, tolerance = 0.01)
})

test_that("Spätgroß-Häufigkeit zählt nur Großwerdungen in years_for_ibnr_pools (wie sicr)", {
  p <- list(first_orig_year = 2000L, last_orig_year = 2003L, years_for_ibnr_pools = 2002:2003)
  ex <- data.frame(Origin_year = 2000:2003, Exposure = 1)
  # n = 2: Großwerdung 2001 (außerhalb des Fensters) und 2002 (im Fenster)
  st <- data.frame(Claim_id = c("a", "b"), oy = c(2000L, 2001L), L = c(2001L, 2002L), L_geschaetzt = FALSE)
  an <- spaetgross_anzahl(st, ex, p, 2003L)
  # im Fenster beobachtet: Anfalljahre 2001, 2002 -> 1 Großwerdung / Exposure 2
  expect_equal(an$lambda[an$Anfalljahr == 2003L & an$n == 2L], 0.5)
})

test_that("Spender für Spätgroßschäden nur aus den Anfalljahren first_orig_year..last_orig_year", {
  p <- c(p_test, list(first_orig_year = 2000L, last_orig_year = 2003L, years_for_ibnr_pools = 2002:2003))
  st <- data.frame(Claim_id = c("alt", "neu"), oy = c(1990L, 2001L), L = c(2002L, 2002L), L_geschaetzt = FALSE)
  d <- data.frame(Claim_id = c("alt", "neu"), Calendar_year = 2002L, cl_pay_i = c(5e5, 6e5), cl_res_i = 0)
  rp <- data.frame(Claim_id = character(0), Entering_year = integer(0))
  e <- spaetgross_eintritte(d, st, p, rp)
  expect_equal(e$Claim_id, "neu")
})
