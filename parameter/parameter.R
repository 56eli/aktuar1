# Parameter des Beispiellaufs (Werte wie im geschützten Rechner /sicr hinterlegt).
# Kommentare: Beschriftung im Rechner. Die fachliche Bedeutung ergibt sich aus dem DAV-Ergebnisbericht.
parameter <- list(
  first_orig_year                = 1989L,  # Erstes Anfalljahr
  last_orig_year                 = 2023L,  # Letztes Anfalljahr
  index_year                     = 2022L,  # Indexjahr
  threshold                      = 400000, # Großschadenschwelle
  reserve_classes                = c(1, 200001, 400001, 700001, 1400001), # Reserveklassen
  expected_year_of_growing_large = 3L,     # Erwartetes Jahr des Großwerdens
  index_gross_future             = 0.03,   # Bruttoinflation (künftig)
  index_re_future                = 0.02,   # Rückversicherungs-Index (künftig)
  years_for_pools                = 2014:2023, # Jahre für Pools
  years_for_ibnr_pools           = 2014:2023, # Jahre für IBNR-Pools
  start_of_tail                  = 17L,    # Beginn Nachlauf
  end_of_tail                    = 50L,    # Ende Nachlauf
  lower_outlier_limit            = -Inf,   # Untere Ausreißergrenze
  upper_outlier_limit            = Inf,    # Obere Ausreißergrenze
  n                              = 1L,     # Simulationen
  seed                           = 42L,    # Zufallsstartwert
  use_annuities                  = TRUE,   # Renten einbeziehen
  use_reinsurance                = TRUE    # Rückversicherung einbeziehen
)
