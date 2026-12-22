#!/usr/bin/env python3
"""Rename files and folders to Unicode NFC.

Apple devices often write names like "Übersicht.md" in decomposed form (NFD).
Git on Linux treats NFC and NFD as two different names, which creates twin
files. This script renames every NFD name below a folder to NFC.

If both forms of a name exist, nothing is renamed and the script exits with 1,
so no file is ever overwritten.

Usage: nfc_names.py FOLDER
"""
import os
import sys
import unicodedata


def normalize(root):
    """Rename names below root to NFC. Return a list of problems (empty = ok)."""
    problems = []
    # bottom-up, so renaming a folder never breaks paths we still have to visit
    for parent, dirs, files in os.walk(root, topdown=False):
        if "/.git" in parent + "/" or os.path.basename(parent) == ".git":
            continue
        for name in dirs + files:
            nfc = unicodedata.normalize("NFC", name)
            if nfc == name:
                continue
            old, new = os.path.join(parent, name), os.path.join(parent, nfc)
            if os.path.lexists(new):
                problems.append(f"Beide Schreibweisen vorhanden, bitte von Hand zusammenführen: {new}")
                continue
            os.rename(old, new)
            print(f"umbenannt: {new}")
    return problems


if __name__ == "__main__":
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        sys.exit("Aufruf: nfc_names.py ORDNER")
    found = normalize(sys.argv[1])
    for line in found:
        print(line, file=sys.stderr)
    sys.exit(1 if found else 0)
