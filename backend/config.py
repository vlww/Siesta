"""Settings from the environment (.env at the project root). Secrets never leave this process."""
import os
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
load_dotenv(ROOT / ".env")


def env(name: str, default: str = "") -> str:
    return os.environ.get(name, default).strip()


SENSORBIO_BASE = "https://api.sensorbio.com"
DEFAULT_LAT, DEFAULT_LON = 30.2849, -97.7341   # Austin (UT campus)
DEFAULT_AGE = 20


def data_source() -> str:
    """'file', 'live' or 'auto' (live when SENSORBIO_API_KEY is set, file otherwise)."""
    src = env("SIESTA_DATA_SOURCE", "auto").lower()
    if src == "auto":
        return "live" if env("SENSORBIO_API_KEY") else "file"
    return src
