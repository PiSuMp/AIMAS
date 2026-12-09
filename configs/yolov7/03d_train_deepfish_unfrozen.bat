@echo off
REM Run A (2026-12-01): DeepFish/OzFish init, ALL layers trainable (--freeze 0), lower start LR (hyp.finetune.yaml: lr0 0.003,
REM otherwise identical to hyp.scratch.custom.yaml). All earlier runs (03_, 03b, 03c) used --freeze 50.
REM Batch 8, not 16: the RTX 5060 Ti has 16 GB and the frozen run already used 12.3 GB at batch 16; overflowing GPU memory
REM does not error on this machine, it silently spills into shared RAM (~4-5x slower) -> watch "Shared GPU memory" in Task Manager.
REM Do NOT start while the RT-DETRv4 run (C:\kilian\results\aimas_rtv4_l_960_run1, ~13 GB) is still training.
REM Full 150-epoch schedule, no early stopping; best.pt = best VALIDATION fitness. Expect >= 5 h.
REM Run after:  conda activate yolov7_aimas
cd /d "%~dp0"
set EPOCHS=150
set RUN=AIMAS_revision_DeepFish_unfrozen
if not exist best_deepfish_ozfish.pt (echo best_deepfish_ozfish.pt is missing in this folder & exit /b 1)
if not exist data\hyp.finetune.yaml (echo data\hyp.finetune.yaml is missing & exit /b 1)
if exist C:\kilian\aimas_runs\%RUN% (echo C:\kilian\aimas_runs\%RUN% already exists - rename or delete it first & exit /b 1)
if not exist C:\kilian\aimas_runs mkdir C:\kilian\aimas_runs
python train.py --weights best_deepfish_ozfish.pt --cfg cfg/training/yolov7-custom.yaml --data data/aimas_revision.yaml --hyp data/hyp.finetune.yaml --epochs %EPOCHS% --batch-size 8 --img-size 960 960 --freeze 0 --patience 0 --workers 4 --device 0 --project C:/kilian/aimas_runs --name %RUN%
if errorlevel 1 (echo TRAINING FAILED - copy the error above. & exit /b 1)

REM predictions on all annotated images for the val/test evaluation
python detect.py --weights C:/kilian/aimas_runs/%RUN%/weights/best.pt --source C:/kilian/localDatatsets/aimas_dataset/images --img-size 960 --conf-thres 0.05 --iou-thres 0.45 --save-txt --save-conf --nosave --project C:/kilian/aimas_runs --name %RUN%_annotated_preds --exist-ok
echo ALL DONE. Predictions in C:\kilian\aimas_runs\%RUN%_annotated_preds\labels
