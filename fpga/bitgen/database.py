"""Where the SLG47910's device database is: Project-Inkwell/forgefpga-db,
its `slg47910/` -- the routing graph, the template image, the format tables
(forgefpga-db's README says what each file is and where it comes from).

The checkout is `$FORGEFPGA`, by default this repository's submodule `db/`."""
import os
from pathlib import Path

_REPO = Path(__file__).resolve().parent.parent
FORGEFPGA = Path(os.environ.get("FORGEFPGA") or _REPO.parent / "db")
DB = FORGEFPGA / "slg47910"
GRAPH = DB / "graph"
if not GRAPH.is_dir():
    raise SystemExit(f"no SLG47910 device database at {DB}: set FORGEFPGA to a Project-Inkwell/forgefpga-db checkout")
