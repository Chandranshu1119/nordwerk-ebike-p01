"""Bundle app + simulator package into ONE file for Streamlit in Snowflake (paste into Snowsight).

    python scripts/bundle_streamlit.py > app/snowsight_bundle.py

The modules are embedded as source strings and registered as the package `simulator`,
so the app code runs unchanged. Comments and docstrings are stripped to keep it small.
"""
import ast
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def strip(path: Path) -> str:
    tree = ast.parse(path.read_text())
    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.FunctionDef, ast.ClassDef)) and node.body \
                and isinstance(node.body[0], ast.Expr) and isinstance(getattr(node.body[0], "value", None), ast.Constant) \
                and isinstance(node.body[0].value.value, str):
            node.body = node.body[1:] or [ast.Pass()]
    return ast.unparse(tree)


parts = ["import sys, types", "_pkg = types.ModuleType('simulator'); _pkg.__path__ = []; sys.modules['simulator'] = _pkg",
         "def _load(name, src):\n    m = types.ModuleType('simulator.' + name); m.__package__ = 'simulator'\n"
         "    sys.modules['simulator.' + name] = m; setattr(_pkg, name, m); exec(src, m.__dict__)"]
for name in ("rules", "db", "service"):
    src = strip(ROOT / "simulator" / f"{name}.py")
    assert "'''" not in src
    parts.append(f"_load({name!r}, r'''{src}''')")
app = strip(ROOT / "app" / "streamlit_app.py").replace("sys.path.insert(0, str(Path(__file__).resolve().parents[1]))", "pass").replace("from __future__ import annotations\n", "")
parts.append(app)
sys.stdout.write("\n".join(parts) + "\n")
