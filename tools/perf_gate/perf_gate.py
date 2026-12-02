#!/usr/bin/env python3
"""The perf gate: runs the benches on two checkouts of the game, side by side
on one machine, and fails when the newer one is slower.

Comparing two builds on the same machine in the same job is what makes this
work on a shared CI runner, whose speed changes from run to run: the noise is
the same for both sides. Each bench runs `--rounds` times a side, the sides
taking turns (base, head, base, head, ...), and each side keeps its best
round, so one slow moment on the runner does not fail the gate.

    python3 tools/perf_gate/perf_gate.py --godot <godot> --base <dir> --head <dir> \
        [--rounds 2] [--only ashfront,battle] [--out result.json] [--summary summary.md]

Both directories must be checkouts of this project that Godot has imported.
It reads the benches' own output (frame bench `--save` files, the battle
bench's "Processor time" line), so a base from before this script existed
still works. Exits 1 when any bench is slower than its allowance on the head,
or ran on the base and failed on the head.

`.github/workflows/perf.yml` runs it nightly (main against main a day ago)
and on a PR labelled `perf` (the PR against where it branched from main).
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time

# Each bench: how to run it and how slower is judged. `tolerance` is the share
# a number may grow before it fails. Frame bench numbers are the script time a
# frame headless (no rendering), so they track gameplay and posing code, not
# the GPU.
BENCHES = {
	"ashfront": {
		"kind": "frame",
		"label": "Ashfront battle, 120 bots, bodies dressed (frame ms)",
		"args": ["--fixed-fps", "60", "res://tests/frame_bench.tscn", "--", "--look", "--seed", "7",
				"--seconds", "20", "--warmup", "20"],
	},
	"marsh": {
		"kind": "frame",
		"label": "Spore Marsh, bodies dressed (frame ms)",
		"args": ["--fixed-fps", "60", "res://tests/frame_bench.tscn", "--", "--world", "marsh", "--look",
				"--seed", "7", "--seconds", "15", "--warmup", "10"],
	},
	"meridian": {
		"kind": "frame",
		"label": "Meridian, bodies dressed (frame ms)",
		"args": ["--fixed-fps", "60", "res://tests/frame_bench.tscn", "--", "--world", "meridian", "--look",
				"--seed", "7", "--seconds", "15", "--warmup", "10"],
	},
	"battle": {
		"kind": "battle",
		"label": "Server, 150 bots and 32 players (ms a tick)",
		"args": ["res://tests/battle_bench.tscn", "--", "--bots", "150", "--players", "32", "--seconds", "30"],
	},
}

# How much slower is allowed before the gate fails. The frame median and the
# server tick are steady (two runs agree within a few percent); the 1% worst
# frame is noisier.
TOLERANCE = {"median_ms": 0.10, "worst_ms": 0.20, "tick_ms": 0.10}
# Differences smaller than this many ms never fail, whatever the share: a
# 0.3 ms frame does not regress by getting 0.05 ms slower.
FLOOR_MS = 0.5

BATTLE_LINE = re.compile(r"Processor time: ([0-9.]+) ms a tick")


def run_bench(godot, checkout, bench, log_dir, side, round_no):
	"""Runs one bench once; returns its numbers, or None if it failed."""
	spec = BENCHES[bench]
	log_path = os.path.join(log_dir, "%s_%s_%d.log" % (bench, side, round_no))
	args = [godot, "--headless", "--path", checkout] + spec["args"]
	saved = None
	if spec["kind"] == "frame":
		saved = os.path.join(log_dir, "%s_%s_%d.json" % (bench, side, round_no))
		args += ["--save", saved]
	began = time.time()
	with open(log_path, "w") as log:
		try:
			code = subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, timeout=600).returncode
		except subprocess.TimeoutExpired:
			code = -1
	took = time.time() - began
	text = open(log_path, errors="replace").read()
	numbers = None
	if spec["kind"] == "frame":
		if code == 0 and os.path.exists(saved):
			data = json.load(open(saved))
			numbers = {"median_ms": float(data["median_ms"]), "worst_ms": float(data["worst_ms"])}
	else:
		# The battle bench exits 1 over its budget; that is a result, not a crash.
		found = BATTLE_LINE.search(text)
		if found:
			numbers = {"tick_ms": float(found.group(1))}
	print("  %-9s %-4s round %d: %s (%.0f s)" % (bench, side, round_no,
			", ".join("%s %.2f" % kv for kv in numbers.items()) if numbers else "FAILED, see " + log_path, took),
			flush=True)
	return numbers


def best(rounds):
	"""Each number's best (lowest) over the rounds that ran."""
	good = [r for r in rounds if r]
	if not good:
		return None
	return {key: min(r[key] for r in good) for key in good[0]}


def judge(base, head):
	"""Returns (passed, rows) for one bench's best numbers on each side."""
	if base is None and head is None:
		return True, [("(failed on both sides)", None, None, None, "skipped")]
	if head is None:
		return False, [("(ran on the base, failed on the head)", None, None, None, "FAIL")]
	if base is None:
		return True, [("(failed on the base, ran on the head)", None, None, None, "new")]
	passed = True
	rows = []
	for key, was in base.items():
		now = head[key]
		change = now / max(was, 0.001) - 1.0
		ok = change <= TOLERANCE[key] or now - was < FLOOR_MS
		passed = passed and ok
		rows.append((key, was, now, change, "ok" if ok else "FAIL"))
	return passed, rows


def main():
	parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("--godot", required=True)
	parser.add_argument("--base", required=True, help="the older checkout")
	parser.add_argument("--head", required=True, help="the checkout being judged")
	parser.add_argument("--rounds", type=int, default=2)
	parser.add_argument("--only", default="", help="comma-separated benches: " + ",".join(BENCHES))
	parser.add_argument("--out", default="", help="write every number to this JSON file")
	parser.add_argument("--summary", default="", help="append a Markdown table to this file")
	parser.add_argument("--logs", default="", help="keep the bench logs here")
	parser.add_argument("--base-name", default="base")
	parser.add_argument("--head-name", default="head")
	opts = parser.parse_args()

	names = [n for n in opts.only.split(",") if n] or list(BENCHES)
	for name in names:
		if name not in BENCHES:
			sys.exit("unknown bench %s (have %s)" % (name, ", ".join(BENCHES)))
	log_dir = opts.logs or tempfile.mkdtemp(prefix="perf_gate_")
	os.makedirs(log_dir, exist_ok=True)

	result = {"base": opts.base_name, "head": opts.head_name, "benches": {}}
	all_passed = True
	lines = ["### Perf gate: %s against %s" % (opts.head_name, opts.base_name), "",
			"Best of %d rounds a side, headless script time on one runner. Fails past +%d%% median, +%d%% 1%% worst, +%d%% server tick (and at least %.1f ms)." % (
				opts.rounds, TOLERANCE["median_ms"] * 100, TOLERANCE["worst_ms"] * 100, TOLERANCE["tick_ms"] * 100, FLOOR_MS),
			"", "| bench | number | base | head | change | |", "| --- | --- | ---: | ---: | ---: | --- |"]
	for name in names:
		print("%s:" % BENCHES[name]["label"], flush=True)
		rounds = {"base": [], "head": []}
		for round_no in range(1, opts.rounds + 1):
			for side, checkout in (("base", opts.base), ("head", opts.head)):
				rounds[side].append(run_bench(opts.godot, checkout, name, log_dir, side, round_no))
		base, head = best(rounds["base"]), best(rounds["head"])
		passed, rows = judge(base, head)
		all_passed = all_passed and passed
		result["benches"][name] = {"base": base, "head": head, "rounds": rounds, "passed": passed}
		for key, was, now, change, verdict in rows:
			if was is None:
				lines.append("| %s | %s | | | | %s |" % (name, key, verdict))
			else:
				lines.append("| %s | %s | %.2f | %.2f | %+.1f%% | %s |" % (name, key, was, now, change * 100, verdict))
				print("  %s %s: %.2f -> %.2f (%+.1f%%) %s" % (name, key, was, now, change * 100, verdict), flush=True)
	lines += ["", "**%s**" % ("Passed" if all_passed else "Slower than the base: see the FAIL rows"), ""]
	result["passed"] = all_passed
	if opts.out:
		with open(opts.out, "w") as f:
			json.dump(result, f, indent="\t")
	if opts.summary:
		with open(opts.summary, "a") as f:
			f.write("\n".join(lines) + "\n")
	print("\n".join(lines))
	sys.exit(0 if all_passed else 1)


if __name__ == "__main__":
	main()
