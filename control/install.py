"""Compatibility entry point for source checkouts. Life Vision Revelation Control installs via Rust."""
import os
from pathlib import Path

if __name__ == "__main__":
    control = Path(__file__).resolve().parents[1] / "kiroshi-control"
    os.execl(control, str(control), "install")
