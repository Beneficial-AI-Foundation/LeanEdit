#!/usr/bin/env python3
"""Rebuild the native editor, run checks, and compile both PDF documents."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage-only', action='store_true',
                        help='Create a separate release without inspecting or replacing running apps.')
    options = parser.parse_args()
    temporary = ROOT / 'tmp/build'
    temporary.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(temporary))
    commands = [
        ['-m', 'unittest', 'discover', '-s', 'SRC/BUILD', '-p', 'test_build_support.py'],
        ['SRC/BUILD/build.py'] + (['--stage-only'] if options.stage_only else []),
        ['SRC/BUILD/build_document.py'],
    ]
    # The private conversation record is local to the workspace, not published.
    has_conversation = (ROOT / 'answers.tex').is_file()
    if has_conversation:
        commands.append(['SRC/BUILD/build_answers.py'])
    for command in commands:
        print('+', sys.executable, *command, flush=True)
        subprocess.run([sys.executable, *command], cwd=ROOT, env=env, check=True)
    print('Rebuilt editor, native tests, process-guard tests, Lean proofs, and manual.'
          + (' Conversation PDF also rebuilt.' if has_conversation else ''))


if __name__ == '__main__':
    main()
