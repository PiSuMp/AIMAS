"""
predict_rtv4_to_yolo.py - run a trained RT-DETRv4 model on a folder of images and write YOLO-style
prediction files (one <stem>.txt per image: "cls x_c y_c w h conf", normalised), i.e. the same format
as YOLOv7 detect.py --save-txt --save-conf. The output folder can then go straight into
analysis/eval_retrained.py --preds <out> --tag RTDETRv4_L, so both architectures are scored by the
same code, classes, split and thresholds.

Run from the RT-DETRv4 repo root (it imports the repo's engine/ package):
    python predict_rtv4_to_yolo.py -c configs/fish/<run>_rtv4_l.yml \
        -r C:/kilian/results/<run>/best_stg2.pth --images C:/kilian/localDatatsets/aimas_dataset/images \
        --out C:/kilian/aimas_runs/AIMAS_revision_RTDETRv4_L_annotated_preds/labels --size 960 --conf 0.05

Model loading and post-processing are identical to the workspace's tools/inference/torch_inf.py
(checked 2026-12-01), except that --size replaces its hard-coded 640: it MUST equal the training
--imgsz (960 for the AIMAS run). Only the writing of the .txt files is AIMAS-specific.
"""
import argparse, os, sys
import torch, torch.nn as nn
import torchvision.transforms as T
from PIL import Image

sys.path.insert(0, os.getcwd())
from engine.core import YAMLConfig   # noqa: E402  (RT-DETRv4 repo)

ap = argparse.ArgumentParser()
ap.add_argument("-c", "--config", required=True)
ap.add_argument("-r", "--resume", required=True, help="trained checkpoint (.pth)")
ap.add_argument("--images", required=True, help="folder with .jpg/.png images")
ap.add_argument("--out", required=True, help="output folder for YOLO-format .txt files")
ap.add_argument("--conf", type=float, default=0.05, help="keep detections >= conf (low, threshold is chosen later on val)")
ap.add_argument("--size", type=int, default=640, help="network input size (must match training; default config = 640)")
ap.add_argument("--device", default="cuda:0")
a = ap.parse_args()
os.makedirs(a.out, exist_ok=True)

cfg = YAMLConfig(a.config, resume=a.resume)
if "HGNetv2" in cfg.yaml_cfg:
    cfg.yaml_cfg["HGNetv2"]["pretrained"] = False           # don't download ImageNet backbone weights
ck = torch.load(a.resume, map_location="cpu")
state = ck["ema"]["module"] if "ema" in ck else ck["model"]  # EMA weights, as in torch_inf.py
cfg.model.load_state_dict(state)

class Deployed(nn.Module):
    def __init__(self):
        super().__init__()
        self.model, self.post = cfg.model.deploy(), cfg.postprocessor.deploy()
    def forward(self, x, sizes):
        return self.post(self.model(x), sizes)

model = Deployed().to(a.device).eval()
tf = T.Compose([T.Resize((a.size, a.size)), T.ToTensor()])

files = sorted(f for f in os.listdir(a.images) if f.lower().endswith((".jpg", ".jpeg", ".png")))
n_det = 0
with torch.no_grad():
    for k, f in enumerate(files, 1):
        im = Image.open(os.path.join(a.images, f)).convert("RGB"); W, H = im.size
        x = tf(im)[None].to(a.device)
        sizes = torch.tensor([[W, H]], device=a.device)
        labels, boxes, scores = model(x, sizes)             # boxes: xyxy in original pixels
        lines = []
        for c, b, s in zip(labels[0].tolist(), boxes[0].tolist(), scores[0].tolist()):
            if s < a.conf:
                continue
            x0, y0, x1, y1 = max(0, b[0]), max(0, b[1]), min(W, b[2]), min(H, b[3])
            if x1 <= x0 or y1 <= y0:
                continue
            lines.append(f"{int(c)} {(x0+x1)/2/W:.6f} {(y0+y1)/2/H:.6f} {(x1-x0)/W:.6f} {(y1-y0)/H:.6f} {s:.5f}")
        if lines:                                           # like YOLOv7: no file when nothing is detected
            open(os.path.join(a.out, os.path.splitext(f)[0] + ".txt"), "w").write("\n".join(lines) + "\n")
            n_det += len(lines)
        if k % 500 == 0:
            print(f"{k}/{len(files)} images")
print(f"done: {len(files)} images, {n_det} detections >= {a.conf} -> {a.out}")
