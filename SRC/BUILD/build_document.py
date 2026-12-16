#!/usr/bin/env python3
"""Recheck the Lean proofs and compile LeanEdit.tex to LeanEdit.pdf."""
from pathlib import Path
import os
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]

def main():
    temporary = ROOT/'tmp/build'
    temporary.mkdir(parents=True, exist_ok=True)
    os.environ['TMPDIR'] = str(temporary)
    subprocess.run([sys.executable, str(ROOT/'SRC/BUILD/check_proofs.py')], cwd=ROOT, check=True)
    latexmk = shutil.which('latexmk') or '/Library/TeX/texbin/latexmk'
    output = ROOT/'tmp/pdfs/leanedit-latex'
    output.mkdir(parents=True, exist_ok=True)
    subprocess.run([latexmk, '-pdf', '-interaction=nonstopmode', '-halt-on-error',
                    '-file-line-error', '-outdir='+str(output), 'SRC/DOC/LeanEdit.tex'], cwd=ROOT, check=True)
    shutil.copy2(output/'LeanEdit.pdf', ROOT/'LeanEdit.pdf')
    print('Compiled:',ROOT/'LeanEdit.pdf')

if __name__ == '__main__':
    main()
