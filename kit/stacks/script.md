
### Stack: Python scripts & automations
- Setup: `python -m venv .venv` then activate (`.venv\Scripts\activate` on Windows, `source .venv/bin/activate` on Linux) and `pip install -e ".[dev]"`
- Test: `pytest`
- Lint/format: `ruff check .` and `ruff format .`
- Code lives in `src/<package>/`, tests in `tests/`.
- Every script gets a `main()` and a CLI via `argparse`; no logic at import time.
- Scripts must run on both Windows and Linux (use `pathlib`, no hard-coded paths).
