# Indexierung (Bericht 2.1): historische Jahresinflationen werden zu
# kumulierten Uebergangsfaktoren auf das feste Indexjahr hochgerechnet. Fuer
# Jahre nach dem Ende der Historie werden die Parameterindexsaetze verwendet.

build_indices <- function(historic_indices, parameter, max_year = NULL) {
  stopifnot(all(c("Calendar_year", "Index_gross", "Index_re") %in%
                  names(historic_indices)))
  hist <- historic_indices[order(historic_indices$Calendar_year), , drop = FALSE]
  if (is.null(max_year)) {
    horizon <- as.integer(parameter$end_of_tail) +
      max(0L, as.integer(parameter$last_orig_year) -
            as.integer(parameter$first_orig_year)) + 60L
    max_year <- max(hist$Calendar_year) + horizon
  }
  max_year <- max(as.integer(max_year), max(hist$Calendar_year))
  years <- seq.int(min(hist$Calendar_year), max_year)
  rate_g <- rate_r <- numeric(length(years))
  pos <- match(hist$Calendar_year, years)
  rate_g[pos] <- hist$Index_gross
  rate_r[pos] <- hist$Index_re
  future <- years > max(hist$Calendar_year)
  rate_g[future] <- parameter$index_gross_future
  rate_r[future] <- parameter$index_re_future

  # Kumulierte Preisniveaus; die erste Beobachtung erhoeht das Niveau um
  # (1 + Index) der ersten Jahres. Dadurch entspricht der Uebergangsfaktor
  # dem Verhaeltnis Preisniveau(Jahr) / Preisniveau(Indexjahr).
  level_g <- cumprod(1 + rate_g)
  level_r <- cumprod(1 + rate_r)
  iy <- as.integer(parameter$index_year)
  if (!(iy %in% years)) stop("index_year liegt ausserhalb der Indexreihe: ", iy)
  ref_g <- level_g[years == iy]
  ref_r <- level_r[years == iy]

  out <- data.frame(
    Calendar_year = years,
    Index_gross = rate_g,
    Index_re = rate_r,
    Transition_factor_gross = level_g / ref_g,
    Transition_factor_re = level_r / ref_r
  )
  out$Transition_factor <- out$Transition_factor_gross
  out
}

transition_factor <- function(indices, calendar_year, type = c("gross", "re")) {
  type <- match.arg(type)
  col <- if (type == "gross") "Transition_factor_gross" else "Transition_factor_re"
  f <- indices[[col]][match(calendar_year, indices$Calendar_year)]
  if (any(is.na(f))) {
    stop("Kalenderjahr ausserhalb der Indexreihe: ",
         paste(unique(calendar_year[is.na(f)]), collapse = ", "))
  }
  f
}

# Nominalbetrag des Jahres -> Betrag in Preisen des Indexjahres.
index_amount <- function(amount, calendar_year, indices, type = "gross") {
  amount / transition_factor(indices, calendar_year, type = type)
}

# Betrag in Preisen des Indexjahres -> Nominalbetrag des Zahlungsjahres.
deindex_amount <- function(indexed_amount, calendar_year, indices, type = "gross") {
  indexed_amount * transition_factor(indices, calendar_year, type = type)
}

# Reserveklassen: Die uebergebenen Grenzen sind die unteren Grenzen der
# Klassen ab Klasse 2. Klasse 1 enthaelt Reserven < erste Grenze (insbesondere
# Reserve 0); die letzte Klasse ist nach oben offen.
reserve_class <- function(indexed_reserve, reserve_classes) {
  as.integer(findInterval(indexed_reserve, reserve_classes) + 1L)
}
