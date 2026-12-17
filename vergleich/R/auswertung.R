# Auswertung der Läufe aus vergleich/R/rechne.sh: Tabellen nach vergleich/ergebnisse/, Grafiken nach docs/bilder/.
# Aufruf aus der Repo-Wurzel: Rscript vergleich/R/auswertung.R
# Seeds sind zwischen den Methoden nicht vergleichbar (jede zieht anders), verglichen werden Mittel und SD über Seeds.
roh <- "vergleich/roh"; erg <- "vergleich/ergebnisse"; bild <- "docs/bilder"
dir.create(erg, showWarnings = FALSE); dir.create(bild, showWarnings = FALSE, recursive = TRUE)
M <- c("A", "C", "Cx", "D")
lies <- function(m) {
  f <- list.files(roh, sprintf("^%s_s[0-9]+\\.csv$", m), full.names = TRUE)
  stopifnot(length(f) > 0)
  do.call(rbind, lapply(f, function(x) {
    d <- read.csv(x, fileEncoding = "UTF-8"); d$Seed <- as.integer(sub(".*_s([0-9]+)\\.csv$", "\\1", x)); d$Methode <- m; d }))
}
d <- do.call(rbind, lapply(M, lies))
# Spätgroßschäden: A trennt nicht nach Schaden/Rente, darum für alle Methoden zusammengefasst
d$Posten <- with(d, ifelse(Segment == "Groß" & Status == "unbekannt", "Groß unbekannt",
                    ifelse(Segment == "Groß", paste("Groß bekannt", Art), Segment)))
d$Posten[d$Sicht == "netto"] <- d$Segment[d$Sicht == "netto"]
ms <- function(x) c(Mittel = mean(x), SD = sd(x))
je_seed <- aggregate(Betrag ~ Methode + Seed + Sicht + Posten, d, sum)
# fehlende Posten eines Seeds zählen als 0, sonst wäre das Mittel verzerrt
voll <- merge(unique(je_seed[c("Methode", "Sicht", "Posten")]), unique(d[c("Methode", "Seed")]))
je_seed <- merge(voll, je_seed, all.x = TRUE); je_seed$Betrag[is.na(je_seed$Betrag)] <- 0
posten <- do.call(data.frame, aggregate(Betrag ~ Methode + Sicht + Posten, je_seed, function(x) round(ms(x) / 1e6, 2)))
names(posten)[4:5] <- c("Mittel_Mio", "SD_Mio")
gesamt <- do.call(data.frame, aggregate(Betrag ~ Methode + Sicht, aggregate(Betrag ~ Methode + Seed + Sicht, je_seed, sum),
                                        function(x) round(ms(x) / 1e6, 2)))
names(gesamt)[3:4] <- c("Mittel_Mio", "SD_Mio")
gs <- aggregate(Betrag ~ Methode + Seed, je_seed[je_seed$Sicht == "brutto" & je_seed$Posten != "Basis", ], sum)
gross <- do.call(data.frame, aggregate(Betrag ~ Methode, gs, function(x) round(ms(x) / 1e6, 2)))
names(gross)[2:3] <- c("Mittel_Mio", "SD_Mio")
n_seeds <- length(unique(d$Seed))
muster <- aggregate(Betrag ~ Methode + Zahlungsjahr, d[d$Sicht == "brutto" & d$Segment != "Basis", ], sum)
muster$Betrag <- round(muster$Betrag / n_seeds / 1e6, 4)
write.csv(posten, file.path(erg, "posten.csv"), row.names = FALSE, fileEncoding = "UTF-8")
write.csv(gesamt, file.path(erg, "gesamt.csv"), row.names = FALSE, fileEncoding = "UTF-8")
write.csv(gross, file.path(erg, "gross_ohne_basis.csv"), row.names = FALSE, fileEncoding = "UTF-8")
write.csv(muster, file.path(erg, "zahlungsmuster_gross_brutto.csv"), row.names = FALSE, fileEncoding = "UTF-8")
if (file.exists(file.path(roh, "STAND.txt"))) file.copy(file.path(roh, "STAND.txt"), file.path(erg, "STAND.txt"), overwrite = TRUE)

# --- Grafiken: SVG von Hand, damit Text echter Text bleibt (durchsuchbar, klein) ---
farbe <- c(A = "#4c4c4c", C = "#1f77b4", D = "#d62728", Cx = "#9ecae1")
name <- c(A = "A sicr 1.1.1", C = "C cl1", D = "D oc1", Cx = "C ohne Sonderschäden")
de <- function(x, k = 1, plus = FALSE) sub("-", "\u2212", formatC(x, format = "f", digits = k, decimal.mark = ",", flag = if (plus) "+" else ""), fixed = TRUE)
esc <- function(s) gsub("<", "&lt;", gsub("&", "&amp;", s))
svg_text <- function(x, y, s, anchor = "start", size = 12, extra = "")
  sprintf('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="%s" %s>%s</text>', x, y, size, anchor, extra, esc(s))
svg_datei <- function(datei, w, h, inhalt, titel) writeLines(c(
  sprintf('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" font-family="sans-serif" role="img">', w, h, w, h),
  sprintf("<title>%s</title>", esc(titel)), '<rect width="100%" height="100%" fill="white"/>', inhalt, "</svg>"),
  file.path(bild, datei), useBytes = TRUE)

# 1. Posten brutto je Methode: gruppierte waagerechte Balken mit SD-Strich
reihen <- c("Groß bekannt Schaden", "Groß bekannt Rente", "Groß unbekannt", "Sonder", "Basis")
pm <- posten[posten$Sicht == "brutto" & posten$Methode %in% c("A", "C", "D"), ]
x0 <- 190; bw <- 430; maxv <- max(pm$Mittel_Mio + pm$SD_Mio) * 1.05; sk <- bw / maxv; hb <- 14; y <- 40; z <- character()
for (p in reihen) {
  z <- c(z, svg_text(10, y + 1.5 * hb + 4, p, size = 13))
  for (m in c("A", "C", "D")) {
    r <- pm[pm$Posten == p & pm$Methode == m, ]
    if (nrow(r)) {
      z <- c(z, sprintf('<rect x="%d" y="%.1f" width="%.1f" height="%d" fill="%s"/>', x0, y, r$Mittel_Mio * sk, hb - 2, farbe[m]))
      if (r$SD_Mio > 0) z <- c(z, sprintf('<line x1="%.1f" x2="%.1f" y1="%.1f" y2="%.1f" stroke="black"/>',
        x0 + (r$Mittel_Mio - r$SD_Mio) * sk, x0 + (r$Mittel_Mio + r$SD_Mio) * sk, y + hb / 2 - 1, y + hb / 2 - 1))
      z <- c(z, svg_text(x0 + (r$Mittel_Mio + r$SD_Mio) * sk + 4, y + hb - 3, de(r$Mittel_Mio), size = 11))
    } else z <- c(z, svg_text(x0 + 2, y + hb - 3, "– nicht gerechnet", size = 11, extra = 'fill="#888"'))
    y <- y + hb
  }
  y <- y + 14
}
leg <- unlist(lapply(seq_along(c("A", "C", "D")), function(i) { m <- c("A", "C", "D")[i]
  c(sprintf('<rect x="%d" y="12" width="12" height="12" fill="%s"/>', 10 + (i - 1) * 150, farbe[m]),
    svg_text(26 + (i - 1) * 150, 22, name[m], size = 12)) }))
svg_datei("posten.svg", 680, y + 10, c(leg, z),
          sprintf("Mittel über %d Seeds, brutto, Mio. EUR; Strich = ±1 Standardabweichung", n_seeds))

# 2. Brücke von A zu C und zu D (Gesamt brutto)
g <- setNames(gesamt$Mittel_Mio[gesamt$Sicht == "brutto"], gesamt$Methode[gesamt$Sicht == "brutto"])
basis <- setNames(posten$Mittel_Mio[posten$Posten == "Basis" & posten$Sicht == "brutto"],
                  posten$Methode[posten$Posten == "Basis" & posten$Sicht == "brutto"])
schritte <- list(
  C = c("A sicr" = g[["A"]], "+ Basisschäden" = basis[["C"]], "+ Sonderschäden mit HGB-Reserve" = g[["C"]] - g[["Cx"]],
        "+ übrige Unterschiede" = g[["Cx"]] - basis[["Cx"]] - g[["A"]], "C cl1" = g[["C"]]),
  D = c("A sicr" = g[["A"]], "+ Basisschäden" = basis[["D"]], "+ übrige Unterschiede" = g[["D"]] - basis[["D"]] - g[["A"]],
        "D oc1" = g[["D"]]))
bruecke <- do.call(rbind, lapply(names(schritte), function(m) data.frame(Methode = m, Schritt = names(schritte[[m]]),
                                                                          Mio = round(unname(schritte[[m]]), 2))))
write.csv(bruecke, file.path(erg, "bruecke.csv"), row.names = FALSE, fileEncoding = "UTF-8")
maxv <- max(g[c("A", "C", "D")]) * 1.1; sk <- 400 / maxv; x0 <- 250; y <- 20; z <- character()
for (m in names(schritte)) {
  s <- schritte[[m]]; stand <- 0
  for (i in seq_along(s)) {
    ende <- i == length(s); anfang <- i == 1
    von <- if (anfang || ende) 0 else stand; bis <- if (anfang || ende) s[[i]] else stand + s[[i]]
    f <- if (anfang) farbe["A"] else if (ende) farbe[m] else if (s[[i]] >= 0) "#8fbf8f" else "#e6a0a0"
    z <- c(z, svg_text(10, y + 13, names(s)[i], size = 13),
           sprintf('<rect x="%.1f" y="%d" width="%.1f" height="16" fill="%s"/>', x0 + min(von, bis) * sk, y, abs(bis - von) * sk, f),
           svg_text(x0 + max(von, bis) * sk + 4, y + 13, if (anfang || ende) de(s[[i]]) else
             paste0(if (s[[i]] >= 0) "+" else "−", de(abs(s[[i]]))), size = 11))
    stand <- if (anfang) s[[i]] else bis; y <- y + 22
  }
  y <- y + 16
}
svg_datei("bruecke.svg", 720, y, z, "Von A zu C und zu D: Gesamt brutto, Mittel über Seeds, Mio. EUR")

# 3. Auszahlungsmuster: Groß- und Sonderschäden brutto je Zahlungsjahr (ohne Basis, damit A vergleichbar ist)
jj <- 2024:2075; w <- 660; h <- 300; l <- 50; o <- 30; u <- 40
mm <- muster[muster$Methode %in% c("A", "C", "D") & muster$Zahlungsjahr %in% jj, ]
ymax <- ceiling(max(mm$Betrag) / 5) * 5
px <- function(j) l + (j - min(jj)) / (max(jj) - min(jj)) * (w - l - 30)
py <- function(v) o + (1 - v / ymax) * (h - o - u)
z <- c(sprintf('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="#999"/>', l, w - 10, py(0), py(0)))
for (v in seq(0, ymax, by = 5)) z <- c(z, svg_text(l - 6, py(v) + 4, de(v, 0), "end", 11),
  sprintf('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="#eee"/>', l, w - 10, py(v), py(v)))
for (j in seq(2025, 2075, by = 10)) z <- c(z, svg_text(px(j), h - u + 16, j, "middle", 11))
for (m in c("A", "C", "D")) {
  r <- mm[mm$Methode == m, ]; r <- r[order(r$Zahlungsjahr), ]
  z <- c(z, sprintf('<polyline fill="none" stroke="%s" stroke-width="2" points="%s"/>', farbe[m],
                    paste(sprintf("%.1f,%.1f", px(r$Zahlungsjahr), py(r$Betrag)), collapse = " ")))
}
for (i in 1:3) { m <- c("A", "C", "D")[i]
  z <- c(z, sprintf('<rect x="%d" y="%d" width="12" height="3" fill="%s"/>', w - 190, o + 10 + i * 16, farbe[m]),
         svg_text(w - 172, o + 15 + i * 16, name[m], size = 12)) }
z <- c(z, svg_text(10, 14, "Mio. EUR je Jahr", size = 11))
svg_datei("zahlungsmuster.svg", w, h, z, "Groß- und Sonderschäden brutto je Zahlungsjahr, Mittel über Seeds, Mio. EUR")
cat("Seeds:", n_seeds, "\n"); print(gesamt); print(gross); print(bruecke)

# --- Seite: docs/vorlage.html -> docs/index.html; Zahlen nur von hier, damit Text und Rechnung nicht auseinanderlaufen ---
tab <- function(kopf, zeilen, zahl = integer()) {
  zelle <- function(x, i) sprintf(if (i %in% zahl) '<td class="z">%s</td>' else "<td>%s</td>", x)
  c("<table>", paste0("<tr>", paste0("<th>", kopf, "</th>", collapse = ""), "</tr>"),
    apply(zeilen, 1, function(r) paste0("<tr>", paste(mapply(zelle, r, seq_along(r)), collapse = ""), "</tr>")), "</table>")
}
mname <- c(A = '<span class="A">A</span> sicr 1.1.1', C = '<span class="C">C</span> cl1', D = '<span class="D">D</span> oc1')
pm_sd <- function(m, s) paste0(de(m, 2), " ± ", de(s, 2))
g1 <- function(m, sicht) gesamt[gesamt$Methode == m & gesamt$Sicht == sicht, ]
t_gesamt <- tab(c("Umsetzung", "brutto", "netto"), t(sapply(c("A", "C", "D"), function(m)
  c(mname[[m]], pm_sd(g1(m, "brutto")$Mittel_Mio, g1(m, "brutto")$SD_Mio), pm_sd(g1(m, "netto")$Mittel_Mio, g1(m, "netto")$SD_Mio)))), 2:3)
t_gross <- tab(c("Umsetzung", "Groß und Sonder, brutto", "Abweichung zu A"), t(sapply(c("A", "C", "D"), function(m) {
  r <- gross[gross$Methode == m, ]; a <- gross$Mittel_Mio[gross$Methode == "A"]
  c(mname[[m]], pm_sd(r$Mittel_Mio, r$SD_Mio), if (m == "A") "–" else paste0(de(100 * (r$Mittel_Mio / a - 1), 1, plus = TRUE), " %")) })), 2:3)
t_posten <- tab(c("Posten (brutto)", "A", "C", "D"), t(sapply(reihen, function(p) c(p, sapply(c("A", "C", "D"), function(m) {
  r <- pm[pm$Posten == p & pm$Methode == m, ]; if (nrow(r)) pm_sd(r$Mittel_Mio, r$SD_Mio) else "–" })))), 2:4)
t_bruecke <- tab(c("Schritt", "Mio. EUR"), cbind(ifelse(bruecke$Schritt %in% c("C cl1", "D oc1"), paste0("<b>", bruecke$Schritt, "</b>"),
                                                         bruecke$Schritt), de(bruecke$Mio, 2)), 2)
frueh <- sapply(c("A", "C", "D"), function(m) { r <- muster[muster$Methode == m, ]; sum(r$Betrag[r$Zahlungsjahr <= 2028]) / sum(r$Betrag) })
text_muster <- paste0("Bis einschließlich 2028 fließen bei A ", de(100 * frueh[["A"]], 0), " %, bei C ", de(100 * frueh[["C"]], 0),
                      " % und bei D ", de(100 * frueh[["D"]], 0), " % der Zahlungen ab.")
stand <- if (file.exists(file.path(erg, "STAND.txt"))) readLines(file.path(erg, "STAND.txt")) else "unbekannt"
sha <- function(z) substr(sub("^.* ", "", z), 1, 7)
stand_html <- sprintf('A = sicr <a href="https://github.com/dskowasch/sicr/tree/%s">%s</a>, C = <a href="https://github.com/56eli/aktuar1/tree/%s">%s</a>, D = <a href="https://github.com/56eli/aktuar1/tree/%s">%s</a>, %s',
                      sha(stand[1]), sha(stand[1]), sha(stand[2]), sha(stand[2]), sha(stand[3]), sha(stand[3]), stand[4])
unterschiede <- if (file.exists("vergleich/unterschiede.html")) readLines("vergleich/unterschiede.html", encoding = "UTF-8") else "<p>(fehlt)</p>"
seite <- readLines("docs/vorlage.html", encoding = "UTF-8")
ersetze <- list(STAND = stand_html, SEEDS = as.character(n_seeds), TAB_GESAMT = t_gesamt, TAB_GROSS = t_gross,
                TAB_POSTEN = t_posten, TAB_BRUECKE = t_bruecke, TEXT_MUSTER = text_muster, TAB_UNTERSCHIEDE = unterschiede)
for (k in names(ersetze)) seite <- gsub(paste0("{{", k, "}}"), paste(ersetze[[k]], collapse = "\n"), seite, fixed = TRUE)
stopifnot(!any(grepl("{{", seite, fixed = TRUE)))
writeLines(seite, "docs/index.html", useBytes = TRUE)
cat("docs/index.html geschrieben\n")
