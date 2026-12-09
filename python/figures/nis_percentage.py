"""
nis_percentage.py - NIS percentage per transect, AI vs manual (Virginie's counts = transectData.xlsx).

Main result: all transects, each counting equally (unweighted Pearson r, paired difference, Bland-Altman).
Sensitivity (stated as post hoc): transects with >= 5 manually counted individuals of the analysed species.
Inferential test: binomial GLMM on the counts, taken from R/04_agreement_statistics.R (outputs/agreement/ log).
Species: the 17 study species (9 NIS, 8 native); AI = NHeuristic counts.

    python python/figures/nis_percentage.py .        (run from the project root, after R/04_agreement_statistics.R)
    -> outputs/nis_percentage/
"""
import os, re, sys
import numpy as np, pandas as pd
from scipy import stats
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt

VAR = sys.argv[1]
OUT = os.path.join(VAR, "outputs", "nis_percentage"); os.makedirs(OUT, exist_ok=True)
NIS = ["Fistularia_commersonii", "Parupeneus_forsskali", "Pempheris_rhomboidea", "Pterois_miles", "Sargocentron_rubrum",
       "Siganus_luridus", "Siganus_rivulatus", "Stephanolepis_diaspros", "Torquigener_hypselogeneion"]
NAT = ["Chromis_chromis", "Diplodus_sargus", "Diplodus_vulgaris", "Epinephelus_costae", "Epinephelus_marginatus",
       "Oblada_melanura", "Pagrus_pagrus", "Sparisoma_cretense"]
MIN_FISH = 5

ai = pd.read_csv(f"{VAR}/data/nheuristic_combined_all_classes.csv").set_index("videoname").rename(columns={
    "Signaus_luridus": "Siganus_luridus", "Epinephelus_costea": "Epinephelus_costae",
    "Torquigener_flavimaculosus": "Torquigener_hypselogeneion"})
man = pd.read_excel(f"{VAR}/data/transectData.xlsx").set_index("Videoname")
meta = man[["Site", "ID"]]
man.columns = [str(c).strip().replace(" ", "_") for c in man.columns]
man = man.apply(pd.to_numeric, errors="coerce").fillna(0)
idx = ai.index.intersection(man.index)
d = pd.DataFrame({"ai_nis": ai.loc[idx, NIS].sum(1), "ai_all": ai.loc[idx, NIS + NAT].sum(1),
                  "man_nis": man.loc[idx, NIS].sum(1), "man_all": man.loc[idx, NIS + NAT].sum(1)})
d = d.join(meta)
# AI detected no analysed fish -> AI NIS % = 0 (detection failure, kept); manual 0 fish -> undefined (dropped)
undefined = d[d.man_all == 0]
ai_zero = d[(d.ai_all == 0) & (d.man_all > 0)]
d = d[d.man_all > 0].copy()
d["ai"] = np.where(d.ai_all > 0, 100 * d.ai_nis / d.ai_all.where(d.ai_all > 0, 1), 0.0)
d["man"] = 100 * d.man_nis / d.man_all; d["diff"] = d.ai - d.man


def pearson_ci(x, y):
    r, p = stats.pearsonr(x, y); z, se = np.arctanh(r), 1 / np.sqrt(len(x) - 3)
    return r, np.tanh(z - 1.96 * se), np.tanh(z + 1.96 * se), p


r, rl, ru, rp = pearson_ci(d.man, d.ai)
s = d[d.man_all >= MIN_FISH]; r5, r5l, r5u, r5p = pearson_ci(s.man, s.ai)
t = stats.ttest_rel(d.ai, d.man); md = d["diff"].mean(); se = d["diff"].std(ddof=1) / np.sqrt(len(d))
ci = stats.t.ppf(0.975, len(d) - 1) * se
loa = (md - 1.96 * d["diff"].std(ddof=1), md + 1.96 * d["diff"].std(ddof=1))
glmm = ""
log = os.path.join(VAR, "outputs", "agreement", "revision_agreement_log.txt")
if os.path.exists(log):
    m = re.search(r"MethodAI\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\nOdds ratio AI vs Manual: (\S+)", open(log, encoding="utf-8").read())
    if m:
        b, sb = float(m.group(1)), float(m.group(2))
        glmm = (f"binomial GLMM cbind(NIS, native) ~ Method + (1|Site) + (1|Transect): odds ratio AI vs manual "
                f"{float(m.group(5)):.3f} [{np.exp(b - 1.96 * sb):.3f}, {np.exp(b + 1.96 * sb):.3f}], p = {float(m.group(4)):.2g}")
small = d[d.man_all < MIN_FISH]
lines = [
    f"NIS percentage per transect (17 study species; manual = transectData.xlsx; AI = NHeuristic counts)",
    f"Transects: {len(d) + len(undefined)}; manual count 0 analysed fish (undefined, dropped): {len(undefined)}; "
    f"AI detected no analysed fish -> AI NIS % = 0: "
    + ", ".join(f"{v} ({rw.Site} {rw.ID}; manual {int(rw.man_nis)}/{int(rw.man_all)} NIS)" for v, rw in ai_zero.iterrows()),
    f"MAIN (all {len(d)} transects, unweighted): Pearson r = {r:.2f} [{rl:.2f}, {ru:.2f}], p = {rp:.2g}",
    f"  mean AI {d.ai.mean():.1f} %, manual {d.man.mean():.1f} %; difference AI - manual = {md:.1f} pp "
    f"[{md - ci:.1f}, {md + ci:.1f}], paired t = {t.statistic:.2f}, p = {t.pvalue:.2g}; "
    f"Bland-Altman limits {loa[0]:.1f} to {loa[1]:.1f} pp",
    f"SENSITIVITY (post hoc; transects with >= {MIN_FISH} manually counted individuals, n = {len(s)}; removed: "
    + ", ".join(f"{v} ({rw.Site} {rw.ID}: manual {int(rw.man_nis)}/{int(rw.man_all)} NIS, AI {int(rw.ai_nis)}/{int(rw.ai_all)})"
                for v, rw in small.iterrows()) + f"): r = {r5:.2f} [{r5l:.2f}, {r5u:.2f}]",
    f"TEST: {glmm}",
]
open(f"{OUT}/nis_percentage_stats.txt", "w", encoding="utf-8").write("\n".join(lines) + "\n")
d.to_csv(f"{OUT}/nis_percentage_per_transect.csv")
print("\n".join(lines))

# ── figure ────────────────────────────────────────────────────────────────────
plt.rcParams.update({"font.family": "Arial", "font.size": 8})
fig, ax = plt.subplots(figsize=(85 / 25.4, 80 / 25.4), dpi=300)
ax.plot([0, 100], [0, 100], ls=(0, (4, 3)), color="0.55", lw=0.8, zorder=1)
ax.scatter(d.man, d.ai, s=16, color="#257de0", edgecolor="white", linewidth=0.5, zorder=3)
lab = pd.concat([small, ai_zero[~ai_zero.index.isin(small.index)]])
txt = []
for v, rw in lab.iterrows():
    ax.scatter(rw.man, rw.ai, s=16, facecolor="white", edgecolor="#257de0", linewidth=1, zorder=4)
    txt.append(f"{rw.Site} {rw.ID}: manual {int(rw.man_all)} fish, "
               + (f"AI {int(rw.ai_all)}" if rw.ai_all > 0 else "AI none detected"))
if len(lab):                                                  # points coincide at (100, 0): one combined label
    rw = lab.iloc[0]
    ax.annotate("\n".join(txt), (rw.man, rw.ai), xytext=(-8, 14), textcoords="offset points", ha="right",
                va="bottom", fontsize=6.5, arrowprops=dict(arrowstyle="-", color="0.4", lw=0.6, shrinkA=0, shrinkB=3))
ax.text(3, 97, f"r = {r:.2f} (n = {len(d)})\nwithout {', '.join(small.Site + ' ' + small.ID)}: r = {r5:.2f}",
        va="top", fontsize=7)
ax.set_xlim(-3, 103); ax.set_ylim(-3, 103)
ax.set_xlabel("NIS per transect, manual [%]"); ax.set_ylabel("NIS per transect, AI [%]")
ax.set_aspect("equal")
for sp in ("top", "right"): ax.spines[sp].set_visible(False)
ax.grid(color="0.92", lw=0.5); ax.set_axisbelow(True)
fig.tight_layout()
fig.savefig(f"{OUT}/NIS_percentage_correlation_labelled.png", dpi=600)
fig.savefig(f"{OUT}/NIS_percentage_correlation_labelled.pdf")
print(f"-> {OUT}")
