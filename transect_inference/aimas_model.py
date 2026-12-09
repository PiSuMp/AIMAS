"""
aimas_model.py - load the final AIMAS RT-DETRv4-L model and detect on one PIL image.

Identical to python/detection/predict_rtv4_to_yolo.py (used for the val/test predictions scored in Revision I):
EMA weights, PIL RGB -> Resize(960, 960) -> ToTensor, deployed model + post-processor,
boxes clipped to the image, YOLO-format output "cls x_c y_c w h conf" (normalised).
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "RT-DETRv4")
CFG = os.path.join(REPO, "configs", "fish", "aimas_rtv4_l_960_deploy.yml")
WEIGHTS = os.path.join(HERE, "weights", "aimas_rtdetrv4_l_960_best_stg2_ema.pth")
SIZE = 960


def load_model(device="auto"):
    import torch, torch.nn as nn
    import torchvision.transforms as T
    if not os.path.exists(WEIGHTS):
        sys.exit(f"Model weights not found: {WEIGHTS}\n"
                 "Download aimas_rtdetrv4_l_960_best_stg2_ema.pth from Zenodo (see the main README) and put it in weights/.")
    sys.path.insert(0, REPO)
    cwd = os.getcwd(); os.chdir(REPO)                      # config includes are relative to the repo
    try:
        from engine.core import YAMLConfig
        cfg = YAMLConfig(CFG, resume=WEIGHTS)
        if "HGNetv2" in cfg.yaml_cfg:
            cfg.yaml_cfg["HGNetv2"]["pretrained"] = False   # no ImageNet download
        ck = torch.load(WEIGHTS, map_location="cpu", weights_only=False)
        cfg.model.load_state_dict(ck["ema"]["module"])
        model, post = cfg.model.deploy(), cfg.postprocessor.deploy()
    finally:
        os.chdir(cwd)

    class Deployed(nn.Module):
        def __init__(self):
            super().__init__()
            self.model, self.post = model, post

        def forward(self, x, sizes):
            return self.post(self.model(x), sizes)

    dev = ("cuda:0" if torch.cuda.is_available() else "cpu") if device == "auto" else device
    net = Deployed().to(dev).eval()
    tf = T.Compose([T.Resize((SIZE, SIZE)), T.ToTensor()])
    return net, tf, dev


def detect(net, tf, dev, im, conf=0.05):
    """im: PIL RGB image -> list of YOLO lines"""
    import torch
    W, H = im.size
    with torch.no_grad():
        labels, boxes, scores = net(tf(im)[None].to(dev), torch.tensor([[W, H]], device=dev))
    out = []
    for c, b, s in zip(labels[0].tolist(), boxes[0].tolist(), scores[0].tolist()):
        if s < conf:
            continue
        x0, y0, x1, y1 = max(0, b[0]), max(0, b[1]), min(W, b[2]), min(H, b[3])
        if x1 <= x0 or y1 <= y0:
            continue
        out.append(f"{int(c)} {(x0+x1)/2/W:.6f} {(y0+y1)/2/H:.6f} {(x1-x0)/W:.6f} {(y1-y0)/H:.6f} {s:.5f}")
    return out
