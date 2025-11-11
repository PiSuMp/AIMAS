import os
import numpy as np
import pandas as pd
from collections import defaultdict
import glob
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap
import seaborn as sns
import warnings

warnings.filterwarnings("ignore")
IOU_THRESHOLD = 0.5
SCORE_THRESHOLDS = np.arange(0.05, 1.0, 0.05)

def load_classes(class_file):
    with open(class_file, 'r') as f:
        return [line.strip() for line in f.readlines()]

def load_yolo_file(filepath, is_prediction=False):
    data = []
    with open(filepath, 'r') as file:
        for line in file:
            parts = list(map(float, line.strip().split()))
            if is_prediction:
                if len(parts) == 6:
                    class_id, *bbox, conf = parts
                    data.append({'class': int(class_id), 'bbox': bbox, 'conf': conf})
            else:
                if len(parts) == 5:
                    class_id, *bbox = parts
                    data.append({'class': int(class_id), 'bbox': bbox})
    return data

def bbox_iou(box1, box2):
    def to_xyxy(b):
        x, y, w, h = b
        return [x - w / 2, y - h / 2, x + w / 2, y + h / 2]
    
    b1 = to_xyxy(box1)
    b2 = to_xyxy(box2)
    
    xi1 = max(b1[0], b2[0])
    yi1 = max(b1[1], b2[1])
    xi2 = min(b1[2], b2[2])
    yi2 = min(b1[3], b2[3])
    inter_area = max(0, xi2 - xi1) * max(0, yi2 - yi1)

    box1_area = (b1[2] - b1[0]) * (b1[3] - b1[1])
    box2_area = (b2[2] - b2[0]) * (b2[3] - b2[1])
    
    union_area = box1_area + box2_area - inter_area
    return inter_area / union_area if union_area > 0 else 0

def evaluate(pred_folder, gt_folder, threshold, num_classes):
    y_true_all = []
    y_pred_all = []

    tp_per_class = defaultdict(int)
    fp_per_class = defaultdict(int)
    fn_per_class = defaultdict(int)
    confusion_per_class_pair = defaultdict(lambda: defaultdict(int))

    for pred_file in glob.glob(os.path.join(pred_folder, '*.txt')):
        base_name = os.path.basename(pred_file)
        gt_file = os.path.join(gt_folder, base_name)
        if not os.path.exists(gt_file):
            continue

        predictions = [
            p for p in load_yolo_file(pred_file, is_prediction=True)
            if p['conf'] >= threshold and p['class'] != 0
        ]
        groundtruths = [g for g in load_yolo_file(gt_file, is_prediction=False) if g['class'] != 0]
        matched_gt = set()

        for gt in groundtruths:
            y_true_all.append(gt['class'])

        for pred in predictions:
            best_iou = 0
            best_gt_idx = -1
            for idx, gt in enumerate(groundtruths):
                if idx in matched_gt:
                    continue
                iou = bbox_iou(pred['bbox'], gt['bbox'])
                if iou >= IOU_THRESHOLD and iou > best_iou:
                    best_iou = iou
                    best_gt_idx = idx

            if best_gt_idx >= 0:
                matched_gt.add(best_gt_idx)
                gt_class = groundtruths[best_gt_idx]['class']
                pred_class = pred['class']

                y_pred_all.append(pred_class)

                if gt_class == pred_class:
                    tp_per_class[gt_class] += 1
                else:
                    confusion_per_class_pair[gt_class][pred_class] += 1
            else:
                pred_class = pred['class']
                y_pred_all.append(pred_class)
                fp_per_class[pred_class] += 1

        for idx, gt in enumerate(groundtruths):
            if idx not in matched_gt:
                gt_class = gt['class']
                y_pred_all.append(-1)
                fn_per_class[gt_class] += 1

    precision_per_class = {}
    recall_per_class = {}
    f1_per_class = {}

    for class_id in range(num_classes):
        if class_id == 0:
            continue
        tp = tp_per_class[class_id]
        fp = fp_per_class[class_id]
        fn = fn_per_class[class_id]

        precision = tp / (tp + fp) if (tp + fp) > 0 else 1
        recall = tp / (tp + fn) if (tp + fn) > 0 else 1
        f1 = (2 * precision * recall) / (precision + recall) if (precision + recall) > 0 else 0

        precision_per_class[class_id] = precision
        recall_per_class[class_id] = recall
        f1_per_class[class_id] = f1

    return {
        'y_true_all': y_true_all,
        'y_pred_all': y_pred_all,
        'tp_per_class': tp_per_class,
        'fp_per_class': fp_per_class,
        'fn_per_class': fn_per_class,
        'precision_per_class': precision_per_class,
        'recall_per_class': recall_per_class,
        'f1_per_class': f1_per_class,
        'confusion_per_class_pair': confusion_per_class_pair
    }

def run_all_thresholds(pred_folder, gt_folder, num_classes):
    results_by_thresh = {}
    for threshold in SCORE_THRESHOLDS:
        results = evaluate(pred_folder, gt_folder, threshold, num_classes)

        precision_per_class = results['precision_per_class']
        recall_per_class = results['recall_per_class']
        f1_per_class = results['f1_per_class']

        valid_class_ids = [i for i in range(num_classes) if i != 0]
        macro_precision = np.mean([precision_per_class[i] for i in valid_class_ids])
        macro_recall = np.mean([recall_per_class[i] for i in valid_class_ids])
        macro_f1 = (2 * macro_precision * macro_recall) / (macro_precision + macro_recall) if (macro_precision + macro_recall) > 0 else 0

        results_by_thresh[round(threshold, 2)] = {
            'precision_per_class': precision_per_class,
            'recall_per_class': recall_per_class,
            'f1_per_class': f1_per_class,
            'macro_precision': macro_precision,
            'macro_recall': macro_recall,
            'macro_f1': macro_f1,
            'y_true': results['y_true_all'],
            'y_pred': results['y_pred_all'],
            'tp': results['tp_per_class'],
            'fp': results['fp_per_class'],
            'fn': results['fn_per_class'],
            'confusion_per_class_pair': results['confusion_per_class_pair']
        }

    return results_by_thresh

def get_best_threshold(results_by_thresh):
    best_f1 = -1
    best_thresh = None
    for t, scores in results_by_thresh.items():
        f1 = round(scores['macro_f1'], 3)
        if f1 > best_f1 or (f1 == best_f1 and (best_thresh is None or t < best_thresh)):
            best_f1 = f1
            best_thresh = t
    return best_thresh

def compute_ap(recall, precision):
    recall = list(recall)
    precision = list(precision)
    recall, precision = zip(*sorted(zip(recall, precision)))
    recall = list(recall)
    precision = list(precision)

    for i in range(len(precision) - 2, -1, -1):
        precision[i] = max(precision[i], precision[i + 1])

    ap = 0.0
    for i in range(1, len(recall)):
        ap += (recall[i] - recall[i - 1]) * precision[i]

    return ap

def plot_all(results_by_thresh, best_result, class_names, best_thresh):
    thresholds = sorted(results_by_thresh.keys())
    precisions = [results_by_thresh[t]['macro_precision'] for t in thresholds]
    recalls = [results_by_thresh[t]['macro_recall'] for t in thresholds]
    f1s = [results_by_thresh[t]['macro_f1'] for t in thresholds]

    mAP_estimate = compute_ap(recalls, precisions)
    print(f"Estimated mAP (macro-averaged across thresholds): {mAP_estimate:.4f}")

    y_true = best_result['y_true']
    y_pred = best_result['y_pred']
    tp = best_result['tp']
    fp = best_result['fp']
    fn = best_result['fn']
    confusion_per_class_pair = best_result['confusion_per_class_pair']

    filtered_class_ids = [i for i in range(len(class_names)) if i != 0]
    filtered_class_names = [class_names[i] for i in filtered_class_ids]

    cm = np.zeros((len(filtered_class_names), len(filtered_class_names)), dtype=int)
    for gt_class, pred_dict in confusion_per_class_pair.items():
        if gt_class == 0:
            continue
        for pred_class, count in pred_dict.items():
            if pred_class == 0:
                continue
            i = filtered_class_ids.index(gt_class)
            j = filtered_class_ids.index(pred_class)
            cm[i][j] += count

    for i, class_id in enumerate(filtered_class_ids):
        cm[i][i] += tp.get(class_id, 0)

    matrix = np.zeros((len(filtered_class_names) + 1, len(filtered_class_names) + 1), dtype=int)
    matrix[:-1, :-1] = cm
    for i, class_id in enumerate(filtered_class_ids):
        matrix[i, -1] = fp.get(class_id, 0)
        matrix[-1, i] = fn.get(class_id, 0)

    final_labels = filtered_class_names + ["FN"]
    full_col_labels = filtered_class_names + ["FP"]
    df_cm = pd.DataFrame(matrix, index=final_labels, columns=full_col_labels)

    norm_cm = df_cm.copy()
    for i in range(len(filtered_class_names)):
        col_sum = df_cm.iloc[:, i].sum()
        total = col_sum + df_cm.iloc[i, -1]
        if total != 0:
            norm_cm.iloc[:, i] = df_cm.iloc[:, i] / total
            norm_cm.iloc[i, -1] = df_cm.iloc[i, -1] / total
        else:
            norm_cm.iloc[:, i] = 0
            norm_cm.iloc[i, -1] = 0

    fig1, ax1 = plt.subplots(figsize=(12, 6))
    ax1.plot(thresholds, precisions, label='Precision', marker='.', linewidth=2.5)
    ax1.plot(thresholds, recalls, label='Recall', marker='.', linewidth=2.5)
    ax1.plot(thresholds, f1s, label='F1 Score', marker='.', linewidth=2.5)
    ax1.axvline(x=best_thresh, color='red', label='Best Threshold', linewidth=2.5, linestyle='--')
    ax1.set_xlabel('Confidence Threshold', fontsize=20)
    ax1.set_ylabel('Score', fontsize=20)
    ax1.legend(fontsize=14)
    ax1.grid(True)
    props = dict(boxstyle='round,pad=0.4', facecolor='lightyellow', edgecolor='black', alpha=0.9)
    ax1.text(0.95, 0.02, f"mAP: {mAP_estimate:.3f}", transform=ax1.transAxes,
             fontsize=15, verticalalignment='bottom', horizontalalignment='right', bbox=props)
    fig1.tight_layout()
    fig1.savefig('AIMAS_metrics_plot.png', dpi=300, bbox_inches='tight')

    cmap = LinearSegmentedColormap.from_list('white_to_red', ['white', 'darkblue'])
    fig2, ax2 = plt.subplots(figsize=(12, 10))
    sns.heatmap(norm_cm, annot=df_cm, fmt='.0f', cmap=cmap,
                square=True, cbar_kws={'label': ' '}, ax=ax2)
    ax2.set_xlabel("Predicted", fontsize=20)
    ax2.set_ylabel("Ground Truth", fontsize=20)
    ax2.set_xticklabels(full_col_labels, rotation=90, fontsize=15)
    ax2.set_yticklabels(final_labels, fontsize=15)
    fig2.tight_layout()
    fig2.savefig('AIMAS_confusion_matrix_plot.png', dpi=300, bbox_inches='tight')

    fig3, ax3 = plt.subplots(figsize=(12, 10))
    ax3.plot(recalls, precisions, label=' ', marker='o', linewidth=2.5)
    ax3.set_title("Precision-Recall Curve", fontsize=30)
    ax3.set_xlabel("Recall", fontsize=20)
    ax3.set_ylabel("Precision", fontsize=20)
    fig3.tight_layout()
    fig3.savefig('AIMAS_precision_recall_curve.png', dpi=300, bbox_inches='tight')

    plt.show()

def plot_per_class_f1(best_result, class_names, save_path='per_class_f1.png'):
    f1_scores = best_result['f1_per_class']
    tp = best_result['tp']
    fp = best_result['fp']
    fn = best_result['fn']

    filtered_classes = [i for i in range(len(class_names)) if i != 0]

    data = []
    for cls in filtered_classes:
        # Exclude classes with no samples
        total = tp.get(cls, 0) + fp.get(cls, 0) + fn.get(cls, 0)
        if total == 0:
            continue
        data.append({'Class': class_names[cls], 'F1': f1_scores.get(cls, 0)})

    df = pd.DataFrame(data)
    df = df.sort_values(by='F1', ascending=False).reset_index(drop=True)

    plt.figure(figsize=(10, 6))
    plt.barh(df['Class'], df['F1'], color='salmon')
    plt.xlabel('F1 Score', fontsize=14)
    plt.title('Per-Class F1 Scores at Best Threshold', fontsize=16)
    plt.xlim(0, 1)
    plt.gca().invert_yaxis()  # Best performing at the top
    plt.grid(axis='x', linestyle='--', alpha=0.7)
    plt.tight_layout()

    plt.savefig(save_path, dpi=300, bbox_inches='tight')
    plt.show()

if __name__ == "__main__":
    pred_folder = 'detections_dummy'
    gt_folder = 'test_labels'
    class_file = 'classes.txt'

    class_names = load_classes(class_file)
    results = run_all_thresholds(pred_folder, gt_folder, len(class_names))
    best_thresh = get_best_threshold(results)
    best_result = results[best_thresh]
    print(f"\n✅ Best Threshold: {best_thresh:.2f} (F1: {round(best_result['macro_f1'], 2)})")
    print(f"📌 Precision at best_thresh: {best_result['macro_precision']:.4f}")
    print(f"📌 Recall at best_thresh:    {best_result['macro_recall']:.4f}")
    print(f"📌 F1 Score at best_thresh:  {best_result['macro_f1']:.4f}")

    plot_per_class_f1(best_result, class_names, save_path='AIMAS_per_class_performance.png')
    plot_all(results, best_result, class_names, best_thresh)
