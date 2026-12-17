#!/bin/bash
# Rechnet A, C, D (und die Variante C ohne Sonderschäden) über die Seeds 1..S bei n = 1.
# Aufruf aus der Repo-Wurzel: bash vergleich/R/rechne.sh <sicr-Verzeichnis> <sha_C> <sha_D> [S=30]
# Rohdaten: vergleich/roh/<M>_s<seed>.csv (nicht im Repo); danach Rscript vergleich/R/auswertung.R.
set -euo pipefail
SICR=$(realpath "$1"); C=$2; D=$3; S=${4:-30}
ROOT=$(pwd); ROH=$ROOT/vergleich/roh; TMP=$(mktemp -d); mkdir -p "$ROH"
trap 'git -C "$ROOT" worktree remove --force "$TMP/C" 2>/dev/null; git -C "$ROOT" worktree remove --force "$TMP/Cx" 2>/dev/null; git -C "$ROOT" worktree remove --force "$TMP/D" 2>/dev/null; rm -rf "$TMP"' EXIT
git worktree add -q --detach "$TMP/C" "$C"; git worktree add -q --detach "$TMP/Cx" "$C"; git worktree add -q --detach "$TMP/D" "$D"
# Variante: Sonderschäden abgeschaltet, jeder Schaden läuft als Großschaden durch die Pools
sed -i 's/^  zust\$res_i > max_res\[sch\]$/  rep(FALSE, length(zust$res_i))/' "$TMP/Cx/R/sonder.R"
grep -q 'rep(FALSE, length(zust$res_i))' "$TMP/Cx/R/sonder.R"
setseed() { sed -i -E "s/^( *seed *= *)[0-9]+L/\1$2L/" "$1/parameter/parameter.R"; }
for s in $(seq 1 "$S"); do
  Rscript vergleich/R/lauf_A.R "$SICR" 1 "$s" "$ROH/A_s$s.csv"
  for M in C Cx; do
    setseed "$TMP/$M" "$s"; (cd "$TMP/$M" && Rscript R/lauf.R >/dev/null)
    Rscript -e 'a<-commandArgs(TRUE);b<-read.csv(a[1]);b$Sicht<-"brutto";r<-read.csv(a[2]);r<-r[r$Sicht=="netto",]
      write.csv(rbind(b,r[names(b)]),a[3],row.names=FALSE,fileEncoding="UTF-8")' \
      "$TMP/$M/ergebnisse/cashflows_brutto.csv" "$TMP/$M/ergebnisse/cashflows_rv.csv" "$ROH/${M}_s$s.csv"
  done
  setseed "$TMP/D" "$s"; (cd "$TMP/D" && Rscript R/einstieg.R >/dev/null)
  Rscript -e 'a<-commandArgs(TRUE);f<-function(x,s){d<-read.csv(x);names(d)[1:6]<-c("Anfalljahr","Zahlungsjahr","Status","Art","Segment","Betrag");d$Sicht<-s;d}
    write.csv(rbind(f(a[1],"brutto"),f(a[2],"netto")),a[3],row.names=FALSE,fileEncoding="UTF-8")' \
    "$TMP/D/ergebnisse/cashflows_brutto.csv" "$TMP/D/ergebnisse/cashflows_netto.csv" "$ROH/D_s$s.csv"
  echo "Seed $s fertig"
done
printf 'A sicr %s\nC %s\nD %s\nSeeds 1-%s, n = 1\n' "$(git -C "$SICR" rev-parse HEAD)" "$(git rev-parse "$C")" "$(git rev-parse "$D")" "$S" > "$ROH/STAND.txt"
