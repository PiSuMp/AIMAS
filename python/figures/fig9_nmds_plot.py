"""fig9_nmds_plot.py - Fig. 9 in the style of the submitted figure (matplotlib defaults: AI blue, Manual orange,
shaded convex hulls, centroids as crosses). Scores from R/06_NMDS.R.
    python python/figures/fig9_nmds_plot.py outputs/nmds"""
import os, sys
import pandas as pd, numpy as np
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from scipy.spatial import ConvexHull

D = sys.argv[1]
s = pd.read_csv(os.path.join(D, "nmds_scores.csv"))
stress = open(os.path.join(D, "nmds_stats.txt")).read().split("stress ")[1].split()[0]
fig, ax = plt.subplots(figsize=(4.2, 3.6), dpi=300)
for m, c in (("AI", "tab:blue"), ("Manual", "tab:orange")):
    p = s[s.method == m][["NMDS1", "NMDS2"]].values
    h = ConvexHull(p)
    ax.fill(p[h.vertices, 0], p[h.vertices, 1], color=c, alpha=0.2, lw=0)
    ax.scatter(p[:, 0], p[:, 1], color=c, s=14, label=m, zorder=3)
    ax.scatter(*p.mean(0), marker="x", color=c, s=90, linewidths=2.5, zorder=4)
ax.set_xlabel("NMDS1"); ax.set_ylabel("NMDS2")
ax.legend(loc="upper right")
fig.tight_layout()
fig.savefig(os.path.join(D, "Fig9_NMDS.png"), dpi=300); fig.savefig(os.path.join(D, "Fig9_NMDS.pdf"))
print("stress", stress, "->", D)
