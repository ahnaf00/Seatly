import json
import os
from datetime import datetime
from pathlib import Path
from tempfile import TemporaryDirectory

from batch import DHAKA, connect
from dispatch import sync_directory, write_state
from export import export_batch


def scheduled_extract(spool, source_commit):
    spool.mkdir(parents=True, exist_ok=True)
    today = datetime.now(DHAKA).date().isoformat()
    if (spool / today).is_dir():
        return "already_extracted"
    # A later extract from the same lower bound would overlap the outstanding one.
    for batch in spool.glob("????-??-??"):
        state = json.loads((batch / "journal.json").read_bytes())["state"]
        if state not in ("watermark_committed", "run_started", "empty"):
            raise RuntimeError(f"Awaiting watermark commit for {batch.name}")

    with TemporaryDirectory(dir=spool, prefix=".extract-") as temp:
        staging = Path(temp)
        with connect() as conn:
            path = export_batch(conn, staging, source_commit, lag_minutes=5)
        if path is None:
            return "empty"

        manifest = json.loads(path.read_bytes())
        manifest["watermark_from"] = manifest["window_from"]
        manifest["watermark_to"] = manifest["window_to"]
        path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        for file in staging.iterdir():
            with file.open("rb+") as stream:
                os.fsync(stream.fileno())
        write_state(staging, "extracted")
        destination = spool / manifest["business_date"]
        try:
            staging.rename(destination)
        except OSError:
            if destination.is_dir():
                return "already_extracted"
            raise
        sync_directory(spool)
    return "extracted"


if __name__ == "__main__":
    spool = Path(os.environ.get("EXPORT_SPOOL_DIR", "/var/lib/seatly-export/spool"))
    print(scheduled_extract(spool, os.environ["SOURCE_GIT_COMMIT"]))
