"""Console entry point for ``file-cleaner`` and ``python -m filecleaner``."""

from __future__ import annotations

import sys

from . import __version__
from .ui import FileCleanerApp


def main() -> None:
    """Run the app, or print the version and exit for ``--version``.

    The flag exists so packaging can smoke-test the frozen executable without
    a terminal; the Textual app itself never returns on its own.
    """
    if "--version" in sys.argv[1:]:
        print(f"File Cleaner {__version__}")
        return
    FileCleanerApp().run()


if __name__ == "__main__":
    main()
