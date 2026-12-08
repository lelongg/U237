#!/usr/bin/env python3
import argparse
import fnmatch
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCENARIOS = ROOT / "game" / "scenarios"
SUITE = ROOT / "tools" / "scenario_suite.json"
AREAS = ROOT / "tools" / "affected_areas.json"
DEFAULT_SECONDS = 45
SERVER_SUFFIX = "_server"
CI = os.environ.get("GITHUB_ACTIONS") == "true"


def load_suite():
    suite = json.loads(SUITE.read_text())
    listed = {arg for entry in suite for arg in entry["run"] if arg.endswith(".json")}
    for path in sorted(SCENARIOS.glob("*.json")):
        if path.name not in listed and not path.stem.endswith(SERVER_SUFFIX):
            suite.append({"name": path.stem, "run": ["run_scenario.sh", path.name]})
    return suite


def check_coverage(suite):
    listed = {arg for entry in suite for arg in entry["run"] if arg.endswith(".json")}
    orphans = sorted(p.name for p in SCENARIOS.glob(f"*{SERVER_SUFFIX}.json") if p.name not in listed)
    unknown = sorted(name for name in listed if not (SCENARIOS / name).exists())
    for name in orphans:
        print(f"scénario serveur lancé par aucune entrée de tools/scenario_suite.json : {name}", file=sys.stderr)
    for name in unknown:
        print(f"scénario introuvable dans game/scenarios : {name}", file=sys.stderr)
    return not orphans and not unknown


def affected(suite, base):
    changed = subprocess.run(
        ["git", "diff", "--name-only", f"{base}...HEAD"], cwd=ROOT, capture_output=True, text=True, check=True
    ).stdout.split()
    areas = json.loads(AREAS.read_text())
    names = [e["name"] for e in suite]
    if any(f.startswith(prefix) for f in changed for prefix in areas["everything"]):
        return names
    patterns = set(areas["smoke"])
    for f in changed:
        for prefix, globs in areas["areas"].items():
            if f.startswith(prefix):
                patterns.update(globs)
        if f.startswith("game/scenarios/"):
            stem = Path(f).stem
            patterns.update(e["name"] for e in suite if any(Path(a).stem == stem for a in e["run"]))
    return [n for n in names if any(fnmatch.fnmatch(n, p) for p in patterns)]


def shard(suite, k, n):
    loads = [0] * n
    parts = [[] for _ in range(n)]
    for entry in sorted(suite, key=lambda e: -e.get("ci_seconds", DEFAULT_SECONDS)):
        i = loads.index(min(loads))
        parts[i].append(entry["name"])
        loads[i] += entry.get("ci_seconds", DEFAULT_SECONDS)
    return [e for e in suite if e["name"] in parts[k - 1]]


def command(entry, video):
    tool, *args = entry["run"]
    args = [str(SCENARIOS / a) if a.endswith(".json") else a for a in args]
    if video:
        args.append("--video")
    return [str(ROOT / "tools" / tool), *args]


def main():
    parser = argparse.ArgumentParser(description="Lance la batterie de scénarios de tools/scenario_suite.json.")
    parser.add_argument("names", nargs="*", help="entrées à lancer (toutes par défaut)")
    parser.add_argument("--shard", help="K/N : ne lance que la K-ième part sur N")
    parser.add_argument("--video", action="store_true")
    parser.add_argument("--check", action="store_true", help="vérifie seulement la liste (fichiers présents, scénarios serveur lancés)")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--affected", metavar="BASE", help="seulement le lot de base et les scénarios des zones modifiées depuis BASE")
    opts = parser.parse_args()

    suite = load_suite()
    if not check_coverage(suite):
        return 1
    if opts.check:
        return 0
    if opts.names:
        known = {e["name"] for e in suite}
        bad = [n for n in opts.names if n not in known]
        if bad:
            print(f"entrées inconnues : {', '.join(bad)}", file=sys.stderr)
            return 2
        suite = [e for e in suite if e["name"] in opts.names]
    if opts.affected:
        keep = set(affected(suite, opts.affected))
        suite = [e for e in suite if e["name"] in keep]
    if opts.shard:
        k, n = (int(x) for x in opts.shard.split("/"))
        suite = shard(suite, k, n)
    if opts.list:
        for entry in suite:
            print(entry["name"])
        return 0

    results = []
    for entry in suite:
        if CI:
            print(f"::group::{entry['name']}", flush=True)
        start = time.monotonic()
        code = subprocess.call(command(entry, opts.video), cwd=ROOT)
        seconds = round(time.monotonic() - start, 1)
        if CI:
            print("::endgroup::", flush=True)
        result = {"name": entry["name"], "passed": code == 0, "seconds": seconds}
        if "quarantine" in entry:
            result["quarantine"] = entry["quarantine"]
        results.append(result)
        label = "OK  " if code == 0 else ("QUAR" if "quarantine" in entry else "FAIL")
        print(f"{label} {entry['name']} ({seconds} s)", flush=True)
        out = ROOT / "out"
        out.mkdir(exist_ok=True)
        (out / "suite_summary.json").write_text(json.dumps(results, indent=2))

    failed = [r["name"] for r in results if not r["passed"] and "quarantine" not in r]
    quarantined = [f"{r['name']} ({r['quarantine']})" for r in results if not r["passed"] and "quarantine" in r]
    print(f"== {sum(r['passed'] for r in results)}/{len(results)} entrées passées")
    if quarantined:
        print(f"== échecs en quarantaine, non bloquants : {', '.join(quarantined)}")
    if failed:
        print(f"== échecs : {', '.join(failed)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
