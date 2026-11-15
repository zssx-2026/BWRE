#!/usr/bin/env python3
"""BWRE/1 Python CLI entry point: python code/python/cli.py --scene <path.scene>."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from bwre.cli import main  # noqa: E402  (path set up above so the package resolves)

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
