"""E24: how good is VoxCheck with ONLY our own models? (E10 mel CNN + E13 linear-spectrogram CNN, averaged)

No training: it reads the out-of-fold predictions that train.py saved (dataset/processed/cv_E10.pkl, cv_E13.pkl)
and scores them with the same folds and the same metrics as every other row. Takes seconds.

    python scripts/own_only.py

Prints the row and adds / replaces E24 in results/experiments.csv (the app's "How it works" table reads it).
"""
import csv
import os
import pickle
import sys

import numpy as np
from sklearn.model_selection import StratifiedGroupKFold

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import train as T  # noqa: E402

MEMBERS = ["E10", "E13"]
ROW_ID, NAME = "E24", "Ensemble E10 + E13 (only our own models)"
CHANGED = "average of our two CNNs: no reused encoder"


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    D = T.Data(quick=False)
    y, g = D.y[D.rows], D.group[D.rows]
    k = max(2, min(5, *(len(np.unique(g[y == c])) for c in (0, 1))))          # exactly as train.py
    folds = [(D.rows[tr], D.rows[te]) for tr, te in
             StratifiedGroupKFold(n_splits=k, shuffle=True, random_state=42).split(D.hc[D.rows], y, g)]

    fold_p = {}
    for m in MEMBERS:
        path = os.path.join(T.PROC, f"cv_{m}.pkl")
        if not os.path.exists(path):
            sys.exit(f"{path} not found: run python scripts/train.py first (it saves these files).")
        with open(path, "rb") as f:
            fold_p[m] = pickle.load(f)["fold_p"]
        if [len(p) for p in fold_p[m]] != [len(te) for _, te in folds]:
            sys.exit(f"cv_{m}.pkl belongs to other data or folds: rerun python scripts/train.py.")

    scorer = T.Scorer(D, folds)
    res, _ = scorer([np.mean(ps, axis=0) for ps in zip(*(fold_p[m] for m in MEMBERS))])
    print(f"{ROW_ID}  {NAME}")
    print(f"  accuracy {res['acc']:.3f}   ROC-AUC {res['auc']:.3f}   EER {res['eer']:.3f} ± {res['eer_std']:.3f}   "
          f"EER uz/en/ru {res['eer_focus']:.3f}   EER real mic {res['eer_mic']:.3f}")

    path = os.path.join(T.RESULTS, "experiments.csv")
    with open(path, encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    keys = list(rows[0].keys())
    by_id = {r["id"]: r for r in rows}
    new = {"id": ROW_ID, "approach": NAME, "changed": CHANGED, **{k_: res[k_] for k_ in
           ("acc", "f1", "auc", "eer", "eer_std", "eer_focus", "eer_top", "eer_mic")},
           "params": " + ".join(by_id[m]["params"] for m in MEMBERS),
           "ms_per_window": round(sum(float(by_id[m]["ms_per_window"]) for m in MEMBERS), 2), "train_s": 0}
    rows = [r for r in rows if r["id"] != ROW_ID]
    rows.insert(next((i for i, r in enumerate(rows) if r["id"] == "E20"), len(rows)), new)
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=keys, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    print(f"  -> written to {os.path.relpath(path, ROOT)}")


if __name__ == "__main__":
    main()
