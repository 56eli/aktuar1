#!/usr/bin/env python3
"""Macht aus jedem Zeilenzitat `X:N[-M]` einen GitHub-Link auf die zitierte Fassung.

Aufruf: python3 -I vergleich/R/verlinke.py vergleich/methodenmatrix.md
Schreibt die Datei an Ort und Stelle. Bereits verlinkte Zitate bleiben, wie sie
sind, damit ein zweiter Lauf nichts ändert. Der Zitattext selbst bleibt gleich,
damit vergleich/pruefe_zitate.sh ihn weiter gegen .review/ prüfen kann.
"""
import re
import sys

ZIELE = [
    ("A_sicr/", "https://github.com/dskowasch/sicr/blob/c0ad2ad/"),
    ("C_cl1/", "https://github.com/56eli/aktuar1/blob/215ff12/"),
    ("D_oc1/", "https://github.com/56eli/aktuar1/blob/e311078/"),
    ("paper_abgleich_aktuar2.md", "https://github.com/56eli/aktuar2/blob/97d41b7/analyse/paper_abgleich.md"),
    ("parameter.R", "https://github.com/56eli/aktuar1/blob/0924a06/parameter/parameter.R"),
]

ZITAT = re.compile(r"(?<!\[)`([^`\s]+):(\d+)(?:-(\d+))?`(?!\])")


def url(datei, von, bis):
    for praefix, basis in ZIELE:
        if datei == praefix or (praefix.endswith("/") and datei.startswith(praefix)):
            ziel = basis + (datei[len(praefix):] if praefix.endswith("/") else "")
            break
    else:
        raise SystemExit(f"FEHLER: keine Zuordnung für {datei}")
    roh = "?plain=1" if ziel.endswith(".md") else ""
    anker = f"#L{von}" + (f"-L{bis}" if bis else "")
    return ziel + roh + anker


def ersetze(m):
    datei, von, bis = m.group(1), m.group(2), m.group(3)
    return f"[{m.group(0)}]({url(datei, von, bis)})"


def main():
    pfad = sys.argv[1]
    with open(pfad, encoding="utf-8") as f:
        text = f.read()
    neu, n = ZITAT.subn(ersetze, text)
    with open(pfad, "w", encoding="utf-8") as f:
        f.write(neu)
    print(f"{n} Zitate verlinkt")


if __name__ == "__main__":
    main()
