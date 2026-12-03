"""The single-file Snowsight bundle must match the sources (regenerate with scripts/bundle_streamlit.py)."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_snowsight_bundle_is_current():
    out = subprocess.run([sys.executable, str(ROOT / "scripts" / "bundle_streamlit.py")],
                         capture_output=True, text=True, check=True).stdout
    assert (ROOT / "app" / "snowsight_bundle.py").read_text() == out, \
        "run: python scripts/bundle_streamlit.py > app/snowsight_bundle.py"
