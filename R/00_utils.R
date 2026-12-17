# Hilfsfunktionen fuer die unabhaengige R-Umsetzung der stochastischen
# Einzelschadenreservierung (DAV-Ergebnisbericht 04.02.2025).

normalize_gender <- function(g) {
  g <- tolower(trimws(as.character(g)))
  ifelse(g %in% c("w", "f", "female", "weiblich"), "f",
         ifelse(g %in% c("m", "male", "maennlich", "maennlich", "männlich"), "m", g))
}

load_rda_object <- function(path, object_name = NULL) {
  if (!file.exists(path)) stop("Datei nicht gefunden: ", path)
  env <- new.env(parent = emptyenv())
  nm <- load(path, envir = env)
  if (!is.null(object_name)) {
    if (!(object_name %in% nm)) stop("Objekt ", object_name, " nicht in ", path)
    return(env[[object_name]])
  }
  if (length(nm) != 1L) stop("Erwarte genau ein Objekt in ", path, ", gefunden: ",
                             paste(nm, collapse = ", "))
  env[[nm[[1L]]]]
}

claim_sort_key <- function(claim_id) {
  num <- suppressWarnings(as.integer(sub("^[^#]*#", "", as.character(claim_id))))
  num[is.na(num)] <- .Machine$integer.max
  num
}

ensure_dir <- function(path) {
  if (!dir.exists(path)) dir.create(path, recursive = TRUE, showWarnings = FALSE)
  invisible(path)
}

`%||%` <- function(x, y) {
  if (is.null(x) || length(x) == 0L || all(is.na(x))) y else x
}
