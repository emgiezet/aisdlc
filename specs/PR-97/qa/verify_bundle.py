"""Verify PR-97 against the public npm registry; run from any working directory."""

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from urllib.parse import quote
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[3]
PLUGIN = ROOT / "plugins/slop-guard"
BUNDLE = PLUGIN / "tools/node"
LOCK = BUNDLE / "package-lock.json"
BASE = "d651cefabb4cf5e86e190afd181e1bcd2f379094"
CUTOFF = datetime.fromisoformat("2026-12-02T00:00:00+00:00")


def test_uc_1_audit(work):
    subprocess.run(["npm", "audit", "--package-lock-only", "--fetch-retries=0"], cwd=work, check=True)
    print("PR-97 UC-1: npm audit passed", flush=True)


def test_uc_2_strict_install_and_baseline(work):
    subprocess.run(
        ["npm", "ci", "--ignore-scripts", "--strict-peer-deps", "--engine-strict", "--no-audit", "--no-fund"],
        cwd=work, check=True,
    )
    eslint = work / "node_modules/.bin/eslint"
    version = subprocess.check_output([eslint, "--version"], cwd=work, text=True).strip()
    advertised = json.loads((PLUGIN / "tools/tools.lock.json").read_text())["tools"]["eslint-stack"]["version"]
    if version != f"v{advertised}":
        raise ValueError(f"ESLint reports {version}; tool lock advertises {advertised}")

    shutil.copyfile(PLUGIN / "configs/baseline/eslint.config.mjs", work / "eslint.config.mjs")
    shutil.copyfile(PLUGIN / "tests/fixtures/ts/good/sample.tsx", work / "sample.tsx")
    config = json.loads(subprocess.check_output([eslint, "--print-config", "sample.tsx"], cwd=work))
    for rule in ("no-eval", "@typescript-eslint/ban-ts-comment"):
        if config["rules"][rule][0] != 2:
            raise ValueError(f"Shipped TypeScript baseline did not enable {rule} as an error")
    print(f"PR-97 UC-2: strict install passed; ESLint {version} loaded the TypeScript baseline", flush=True)


def versions(lock):
    return {
        (entry.get("name", path.rsplit("node_modules/", 1)[-1]), entry["version"])
        for path, entry in lock["packages"].items() if path and not entry.get("link")
    }


def publication(pin):
    name, version = pin
    with urlopen(f"https://registry.npmjs.org/{quote(name, safe='')}", timeout=10) as response:
        published = json.load(response)["time"][version]
    when = datetime.fromisoformat(published.replace("Z", "+00:00"))
    if when > CUTOFF:
        raise ValueError(f"{name}@{version} published {published}, after {CUTOFF.isoformat()}")
    return when, name, version


def test_uc_3_publication_hold():
    baseline = json.loads(subprocess.check_output(["git", "show", f"{BASE}:{LOCK.relative_to(ROOT)}"], cwd=ROOT))
    introduced = versions(json.loads(LOCK.read_text())) - versions(baseline)
    if not introduced:
        raise ValueError("No new versions relative to the pre-update bundle")
    with ThreadPoolExecutor(max_workers=8) as workers:
        when, name, version = max(workers.map(publication, sorted(introduced)))
    print(f"PR-97 UC-3: {len(introduced)} new versions within hold; newest {name}@{version} at {when.isoformat()}")


if __name__ == "__main__":
    with TemporaryDirectory() as scratch:
        work = Path(scratch)
        for name in ("package.json", "package-lock.json"):
            shutil.copyfile(BUNDLE / name, work / name)
        test_uc_1_audit(work)
        test_uc_2_strict_install_and_baseline(work)
    test_uc_3_publication_hold()
