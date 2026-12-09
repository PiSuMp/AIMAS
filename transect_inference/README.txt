AIMAS - transect inference with the final RT-DETRv4-L model
===========================================================

Runs the detector used in the manuscript on underwater transect videos. The transect videos of the study are
not public; the detections they produced are in data/transect_detections_RTDETRv4.txt.gz, and every transect
result in the manuscript can be reproduced from that file (see the main README). This package documents how
the detections were made and lets the model be applied to new videos.

What it does
------------
For every video it takes one frame per second (the frame at second 1, 2, 3, ...), runs RT-DETRv4-L
(960 x 960 px input, EMA weights of the final checkpoint) and writes one YOLO label file per frame:

    <OUT>\labels\<video name>_1.txt, <video name>_2.txt, ...     lines: cls x y w h conf  (conf >= 0.05)

Frames without any detection get no file. All detections down to confidence 0.05 are kept; the thresholds are
applied in the counting step (python/counting/01_counting.py): 0.48 for the NHeuristic abundance counts and
0.58 (detected in at least 2 frames) for presence/absence, both chosen on the validation clips.

Video names: the counting step groups label files by the first four '_'-separated parts of the name, as in the
study (transect_<date>_<AM|PM>_<camera>, e.g. transect_20241031_AM_GP1).

Requirements
------------
- Windows with Anaconda/Miniconda or Python 3.10-3.12 (the .bat files; on Linux/macOS run the Python commands
  directly after installing PyTorch and requirements.txt).
- An NVIDIA GPU is strongly recommended. The 86 study transects (about 7 h of video, ~26,000 frames) took
  3.4 h on a laptop RTX 5060, including frame extraction. CPU works but is slow (about 1-3 s per frame).
- The model weights from Zenodo (see the main README):
      weights\aimas_rtdetrv4_l_960_best_stg2_ema.pth   (127 MB, md5 92186e8ab98588313cd92125044d3379)

Steps
-----
1. 01_setup.bat                              (once) creates the Python environment "aimas_rtdetr" (GPU PyTorch
                                             if an NVIDIA GPU is found) and runs the self-test. It must end
                                             with "SELF-TEST PASSED".
2. 02_check.bat <video folder> <out folder>  lists all videos with name, fps and duration, without running the
                                             detector (also saved as check_report.txt). Check: one video per
                                             transect, unique names, no "!!" warnings. If the videos are GoPro
                                             files (GX01....MP4) in one folder per transect, add --name folder
                                             to the python line in 02_check.bat and 03_run.bat.
3. 03_run.bat <video folder> <out folder>    runs the detector. Output in <out folder>:
                                                 labels\        the label files
                                                 manifest.csv   one line per finished video
                                                 run_info.txt   weights, settings, device
                                             It can be stopped (Ctrl+C) and restarted; finished videos are
                                             skipped, an interrupted video is redone.

Equivalent without the .bat files:
    python selftest.py
    python run_transects.py --videos <video folder> --out <out folder> [--check] [--name folder]

Then, from the repository root:
    python python/counting/00_collect_labels.py <out folder>/labels <table.txt>
    python python/counting/01_counting.py <table.txt> <count folder> 0.48 0.58 frames fixed

Contents
--------
run_transects.py   video sampling + detection + manifest
aimas_model.py     model loading and detection (identical to python/detection/predict_rtv4_to_yolo.py, which
                   produced the validation/test predictions in data/predictions/)
selftest.py        compares predictions on 4 annotated test images (selftest\images) with those made on the
                   training machine (selftest\reference_labels)
RT-DETRv4\         model code (engine\) and configuration from RT-DETRv4 (Liao et al. 2025; Apache-2.0 licence,
                   see RT-DETRv4\LICENSE). configs\fish\aimas_rtv4_l_960_deploy.yml is the configuration of the
                   final model; the paths in it (training data, DINOv3 teacher) are only used for training and
                   are not needed for inference.
Class order: the 29 classes in data/splits/class_names.txt.
