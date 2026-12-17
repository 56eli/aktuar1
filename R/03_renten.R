# Renten (Bericht 2.3.2, 2.4.6, 2.4.7): Sterbetafel, Altersverschiebung,
# deterministische und stochastische Rentenzahlungen, Charakteristiken
# historischer Rentenanerkennungen.

prepare_mortality <- function(mortality, age_shift) {
  g <- normalize_gender(mortality$Gender)
  ash_g <- normalize_gender(age_shift$Gender)
  make_prob <- function(gg) {
    sub <- mortality[g == gg, , drop = FALSE]
    sub <- sub[order(sub$Age), , drop = FALSE]
    stats::setNames(as.numeric(sub$Probability), as.character(sub$Age))
  }
  make_shift <- function(gg) {
    sub <- age_shift[ash_g == gg, , drop = FALSE]
    sub <- sub[order(sub$Birth_year), , drop = FALSE]
    stats::setNames(as.numeric(sub$Age_shift), as.character(sub$Birth_year))
  }
  pf <- make_prob("f"); pm <- make_prob("m")
  list(
    prob_f = pf, prob_m = pm,
    min_age = min(mortality$Age), max_age = max(mortality$Age),
    shift_f = make_shift("f"), shift_m = make_shift("m")
  )
}

age_shift_at <- function(mort_obj, gender, birth_year) {
  gender <- normalize_gender(gender)
  birth_year <- as.integer(birth_year)
  out <- numeric(length(gender))
  for (gg in c("f", "m")) {
    sel <- which(gender == gg)
    if (length(sel) == 0L) next
    tab <- if (gg == "f") mort_obj$shift_f else mort_obj$shift_m
    if (length(tab) == 0L) {
      out[sel] <- 0
      next
    }
    yrs <- as.integer(names(tab))
    by <- pmin(pmax(birth_year[sel], min(yrs)), max(yrs))
    out[sel] <- unname(tab[as.character(by)])
  }
  sel_na <- which(is.na(gender) | gender == "")
  if (length(sel_na) > 0L) out[sel_na] <- 0
  out
}

death_prob_at <- function(mort_obj, gender, birth_year, calendar_year) {
  gender <- normalize_gender(gender)
  n <- max(length(gender), length(birth_year), length(calendar_year))
  if (length(gender) == 1L) gender <- rep(gender, n)
  if (length(birth_year) == 1L) birth_year <- rep(birth_year, n)
  if (length(calendar_year) == 1L) calendar_year <- rep(calendar_year, n)
  shift <- age_shift_at(mort_obj, gender, birth_year)
  age <- as.integer(round(calendar_year - birth_year + shift))
  age <- pmin(pmax(age, mort_obj$min_age), mort_obj$max_age)
  out <- numeric(n)
  for (gg in c("f", "m")) {
    sel <- which(gender == gg)
    if (length(sel) == 0L) next
    tab <- if (gg == "f") mort_obj$prob_f else mort_obj$prob_m
    out[sel] <- unname(tab[as.character(age[sel])])
  }
  out[is.na(out)] <- 1
  pmin(pmax(out, 0), 1)
}

death_prob_year <- function(mort_obj, gender, birth_year, calendar_year) {
  death_prob_at(mort_obj, gender, birth_year, calendar_year)
}

# Wahrscheinlichkeit, vom Beginn des Jahres from_year bis zum Beginn des
# Jahres to_year zu ueberleben (Produkt ueber die Todesjahre from_year..to_year-1).
survival_prob <- function(mort_obj, gender, birth_year, from_year, to_year) {
  n <- length(to_year)
  if (n == 0L) return(numeric(0))
  out <- numeric(n)
  for (i in seq_len(n)) {
    if (is.na(from_year) || is.na(to_year[i]) || to_year[i] <= from_year) {
      out[i] <- 1
      next
    }
    ky <- seq.int(from_year, to_year[i] - 1L)
    q <- death_prob_at(mort_obj, gender, birth_year, ky)
    out[i] <- prod(1 - q)
  }
  out
}

# Zieht ein Todesjahr. Person wird ab Beginn von start_check_year als lebend
# betrachtet; stirbt sie im Jahr k, wird die Rente im Jahr k noch voll
# gezahlt (Bericht 2.4.6).
sample_death_year <- function(mort_obj, gender, birth_year, start_check_year,
                              u = stats::runif(1)) {
  max_year <- as.integer(birth_year) + 140L
  cum <- 0
  surv <- 1
  for (k in seq.int(as.integer(start_check_year), max_year)) {
    qk <- death_prob_at(mort_obj, gender, birth_year, k)
    p <- surv * qk
    cum <- cum + p
    if (u <= cum) return(as.integer(k))
    surv <- surv * (1 - qk)
    if (surv <= 1e-15) return(as.integer(k))
  }
  as.integer(max_year + 1L)
}

contract_from_active <- function(row, valuation_year) {
  list(
    start_year = as.integer(row$Annuity_start),
    end_year = as.integer(row$Annuity_end),
    birth_year = as.integer(row$Birth_year),
    gender = row$Gender,
    base_payment = as.numeric(row$Annual_payment),
    base_year = as.integer(row$Calendar_year %||% valuation_year),
    dynamic = as.numeric(row$Dynamic %||% 0),
    recognition_year = as.integer(row$Calendar_year %||% valuation_year),
    alive_from = as.integer(valuation_year) + 1L
  )
}

contract_from_pool_row <- function(row, recognition_year) {
  old_enter <- as.integer(row$Entering_year)
  old_start <- as.integer(row$Annuity_start)
  old_end <- as.integer(row$Annuity_end)
  age_enter <- old_enter - as.integer(row$Birth_year)
  delay <- max(0L, old_start - old_enter)
  new_start <- as.integer(recognition_year) + delay
  dur <- if (old_end > 0L) old_end - old_start else 0L
  new_end <- if (dur > 0L) new_start + dur else 0L
  new_birth <- as.integer(recognition_year) - age_enter
  list(
    start_year = new_start,
    end_year = new_end,
    birth_year = new_birth,
    gender = row$Gender,
    base_payment = as.numeric(row$Annual_payment),
    base_year = old_enter,
    dynamic = as.numeric(row$Dynamic %||% 0),
    recognition_year = as.integer(recognition_year),
    alive_from = as.integer(recognition_year)
  )
}

annuity_payment_nominal <- function(contract, calendar_year, indices) {
  ratio <- transition_factor(indices, calendar_year, "gross") /
    transition_factor(indices, contract$base_year, "gross")
  dyn_exp <- pmax(0, calendar_year - contract$start_year)
  contract$base_payment * ratio * (1 + contract$dynamic)^dyn_exp
}

annuity_end_year <- function(contract) {
  if (!is.null(contract$end_year) && !is.na(contract$end_year) &&
      contract$end_year > 0L) {
    as.integer(contract$end_year)
  } else {
    # Offenes Ende: hoechstens bis zum Mortalitaetsende (q = 1 bei Alter 121).
    as.integer(contract$birth_year) + 140L
  }
}

annuity_flow_deterministic <- function(contract, indices, mort_obj,
                                       output_from_year) {
  start <- max(as.integer(contract$start_year), as.integer(output_from_year))
  end <- annuity_end_year(contract)
  if (start > end) {
    return(data.frame(Calendar_year = integer(0), Betrag = numeric(0)))
  }
  yrs <- seq.int(start, end)
  surv <- survival_prob(mort_obj, contract$gender, contract$birth_year,
                        contract$alive_from, yrs)
  # Bei aktiven Renten ist die Person zum Bewertungsstichtag bekannt; die
  # Zahlung im ersten Folgejahr erfolgt mit Wahrscheinlichkeit 1, danach mit
  # der Ueberlebenswahrscheinlichkeit ab dem ersten Folgejahr.
  keep <- surv > 0
  if (!any(keep)) {
    return(data.frame(Calendar_year = integer(0), Betrag = numeric(0)))
  }
  yrs <- yrs[keep]; surv <- surv[keep]
  amt <- annuity_payment_nominal(contract, yrs, indices) * surv
  data.frame(Calendar_year = yrs, Betrag = amt)
}

annuity_flow_stochastic <- function(contract, indices, mort_obj,
                                    output_from_year) {
  start_check <- if (!is.null(contract$recognition_year)) {
    max(as.integer(contract$recognition_year), as.integer(output_from_year))
  } else {
    as.integer(output_from_year)
  }
  death_year <- sample_death_year(mort_obj, contract$gender,
                                  contract$birth_year, start_check)
  start <- max(as.integer(contract$start_year), as.integer(output_from_year))
  end <- min(annuity_end_year(contract), death_year)
  if (start > end) {
    return(data.frame(Calendar_year = integer(0), Betrag = numeric(0)))
  }
  yrs <- seq.int(start, end)
  amt <- annuity_payment_nominal(contract, yrs, indices)
  data.frame(Calendar_year = yrs, Betrag = amt)
}

build_annuity_recognition_map <- function(pool_of_annuities) {
  if (nrow(pool_of_annuities) == 0L) return(list())
  keys <- paste(pool_of_annuities$Claim_id,
                pool_of_annuities$Entering_year, sep = "|")
  split(seq_len(nrow(pool_of_annuities)), keys)
}

lookup_annuity_key <- function(map, claim_id, year) {
  key <- paste(claim_id, year, sep = "|")
  if (!(key %in% names(map))) return(NA_character_)
  key
}
