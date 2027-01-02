"""Resolve the rendered manifest in the destination workspace."""

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def resolve(source, tests="plain"):
    cmd = ["./buck2", "mod", "resolve"]
    if tests == "inline":
        # The registry supplies both mtest packages even for Git toolchains.
        return subprocess.run(["./buckmod", "sync"], check=False).returncode
    if source == "git":
        return subprocess.run(cmd, check=False).returncode
    if source != "registry":
        raise SystemExit(f"Unknown dependency source: {source}")

    # Buck2 reads --records relative to the project and rechecks the file
    # before replacing the lock. Keep it available for the whole command.
    with tempfile.TemporaryDirectory(dir=Path.cwd()) as directory:
        records = Path(directory) / "records.json"
        shutil.copyfile(Path(__file__).with_name("records.json"), records)
        cmd.extend(["--records", str(records.relative_to(Path.cwd()))])
        return subprocess.run(cmd, check=False).returncode


if __name__ == "__main__":
    sys.exit(resolve(*sys.argv[1:]))
