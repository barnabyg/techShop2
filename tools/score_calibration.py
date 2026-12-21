#!/usr/bin/env python3
"""Score blind calibration guesses against the art-lead gold set (#6).

Usage (from the repository root):

    python tools/score_calibration.py \
        --gold data/gold_set.json \
        --guesses data/calibration/blind-guesses.json \
        --mapping <mapping.json>

The mapping file (capture id -> view name) is produced at capture time and
kept sealed until scoring, so guesses are recorded blind. Exits 1 when
Front3m, pooled 3 m, or overall naming accuracy is below the gold-set
threshold.
Stdlib only.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gold", type=Path, default=Path("data/gold_set.json"))
    parser.add_argument(
        "--guesses", type=Path, default=Path("data/calibration/blind-guesses.json")
    )
    parser.add_argument("--mapping", type=Path, required=True)
    args = parser.parse_args()

    gold = load_json(args.gold)
    guesses_doc = load_json(args.guesses)
    mapping = load_json(args.mapping)
    thresholds = gold.get("thresholds", {})

    kinds = ["keyboard", "mouse"]
    # Confusion matrix: actual kind -> predicted kind ("missed" when absent).
    matrix = {actual: {predicted: 0 for predicted in [*kinds, "missed"]} for actual in kinds}
    feature_seen = {kind: 0 for kind in kinds}
    feature_expected = {kind: 0 for kind in kinds}
    per_view: dict[str, dict] = {}
    false_positives = 0
    total_expected = 0
    total_correct = 0
    three_m_expected = 0
    three_m_correct = 0

    for capture_id, view_name in sorted(mapping.items()):
        view = gold["views"].get(view_name)
        guess = guesses_doc["guesses"].get(capture_id)
        if view is None or guess is None:
            print(f"FAIL: no gold entry or guess for {capture_id} -> {view_name}")
            return 1
        expected = list(view["expected_products"])
        predicted = list(guess.get("products", []))
        correct = 0
        for actual in expected:
            total_expected += 1
            if actual in predicted:
                matrix[actual][actual] += 1
                correct += 1
            elif predicted:
                matrix[actual][predicted[0]] += 1
            else:
                matrix[actual]["missed"] += 1
        total_correct += correct
        for extra in predicted:
            if extra not in expected:
                false_positives += 1
        for kind, features in (view.get("expected_features") or {}).items():
            feature_expected[kind] += len(features)
            feature_seen[kind] += len(set(guess.get("features", {}).get(kind, [])) & set(features))
        per_view[view_name] = {
            "expected": expected,
            "predicted": predicted,
            "correct": correct,
            "accuracy": correct / len(expected) if expected else 1.0,
        }
        if float(view.get("distance_m", 0.0)) == 3.0:
            three_m_expected += len(expected)
            three_m_correct += correct

    overall = total_correct / total_expected if total_expected else 1.0
    front = per_view.get("Front3m", {})
    print("Calibration results (blind guesses vs art-lead gold set)")
    for view_name in sorted(per_view):
        entry = per_view[view_name]
        print(
            f"  {view_name}: {entry['correct']}/{len(entry['expected'])} "
            f"accuracy={entry['accuracy']:.2f} predicted={entry['predicted']}"
        )
    print(f"  overall: {total_correct}/{total_expected} accuracy={overall:.2f}")
    three_m_accuracy = three_m_correct / three_m_expected if three_m_expected else 1.0
    print(
        f"  3m pooled: {three_m_correct}/{three_m_expected} accuracy={three_m_accuracy:.2f}"
    )
    print(f"  false positives: {false_positives}")
    print("  confusion matrix (actual -> predicted):")
    for actual in kinds:
        row = ", ".join(f"{predicted}={count}" for predicted, count in matrix[actual].items())
        print(f"    {actual}: {row}")
    for kind in kinds:
        if feature_expected[kind]:
            print(
                f"  signature features {kind}: "
                f"{feature_seen[kind]}/{feature_expected[kind]}"
            )

    failed = False
    front_min = thresholds.get("front_3m_accuracy_min", 0.8)
    overall_min = thresholds.get("overall_accuracy_min", 0.8)
    if front and front["accuracy"] < front_min:
        print(f"FAIL: Front3m accuracy {front['accuracy']:.2f} < {front_min}")
        failed = True
    if three_m_expected and three_m_accuracy < front_min:
        print(f"FAIL: pooled 3m accuracy {three_m_accuracy:.2f} < {front_min}")
        failed = True
    if overall < overall_min:
        print(f"FAIL: overall accuracy {overall:.2f} < {overall_min}")
        failed = True
    if failed:
        return 1
    print("CALIBRATION PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
