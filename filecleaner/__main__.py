"""Console entry point for ``file-cleaner`` and ``python -m filecleaner``."""

from __future__ import annotations

from .ui import FileCleanerApp


def main() -> None:
    FileCleanerApp().run()


if __name__ == "__main__":
    main()
