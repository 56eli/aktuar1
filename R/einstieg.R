#!/usr/bin/env Rscript
# Einstiegsskript: reproduziert die Ergebnisse aus daten/ und parameter/
# mit festem Seed (parameter$seed) und n Pfaden (Mittel ueber die Pfade) und
# schreibt die Cashflow-CSVs nach ergebnisse/.

args <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args, value = TRUE)
if (length(file_arg) > 0L) {
  script_path <- normalizePath(sub("^--file=", "", file_arg[[1L]]))
  root_dir <- dirname(dirname(script_path))
} else {
  root_dir <- normalizePath(getwd())
}
if (!file.exists(file.path(root_dir, "parameter", "parameter.R"))) {
  root_dir <- normalizePath(getwd())
}

r_files <- sort(list.files(file.path(root_dir, "R"),
                           pattern = "^[0-9][0-9]_.*\\.R$",
                           full.names = TRUE))
for (f in r_files) source(f)

old_wd <- getwd()
setwd(root_dir)
on.exit(setwd(old_wd), add = TRUE)

t0 <- proc.time()[["elapsed"]]
res <- run_simulation(
  data_dir = file.path(root_dir, "daten"),
  parameter_file = file.path(root_dir, "parameter", "parameter.R"),
  output_dir = file.path(root_dir, "ergebnisse"),
  save_output = TRUE
)
elapsed <- proc.time()[["elapsed"]] - t0

cat("Lauf abgeschlossen (n =", res$parameter$n,
    ", seed =", res$parameter$seed, ")\n")
cat("Bewertungsjahr:", res$valuation_year, "\n")
cat("Schaeden:", res$n_claims, "davon Gross:", res$n_large,
    "Sonder:", res$n_sonder, "\n")
cat("Pool-Beobachtungen: regular =", res$pools$n_regular,
    ", tail =", res$pools$n_tail, "\n")
cat("Brutto-Cashflow-Zeilen:", nrow(res$brutto),
    ", Summe:", round(sum(res$brutto$Betrag), 2), "\n")
cat("Laufzeit (s):", round(elapsed, 2), "\n")
