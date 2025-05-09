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
    confusion_per_class_pair = defaultdict(lambda: defaultdict(int))  # Track class pair misclassifications

    for pred_file in glob.glob(os.path.join(pred_folder, '*.txt')):
        base_name = os.path.basename(pred_file)
        gt_file = os.path.join(gt_folder, base_name)
        if not os.path.exists(gt_file):
            continue

        predictions = [p for p in load_yolo_file(pred_file, is_prediction=True) if p['conf'] >= threshold]
        groundtruths = load_yolo_file(gt_file, is_prediction=False)
        matched_gt = set()

        # Add ground truth labels to y_true_all for every ground truth
        for gt in groundtruths:
            if gt['class'] >= num_classes:
                print(f"⚠️ Found ground truth class {gt['class']} which is >= number of classes ({num_classes}) in file: {gt_file}")
            y_true_all.append(gt['class'])  # Append each ground truth class to y_true_all

        # Process each prediction
        for pred in predictions:
            best_iou = 0
            best_gt_idx = -1
            # Check for matching ground truth with the prediction
            for idx, gt in enumerate(groundtruths):
                if idx in matched_gt:
                    continue
                iou = bbox_iou(pred['bbox'], gt['bbox'])
                if iou >= IOU_THRESHOLD and iou > best_iou:
                    best_iou = iou
                    best_gt_idx = idx

            if best_gt_idx >= 0:  # A match was found
                matched_gt.add(best_gt_idx)
                gt_class = groundtruths[best_gt_idx]['class']
                pred_class = pred['class']

                y_pred_all.append(pred_class)  # Append the predicted class to y_pred_all

                if gt_class == pred_class:
                    tp_per_class[gt_class] += 1
                else:
                    confusion_per_class_pair[gt_class][pred_class] += 1
            else:  # No match found, so it's a false positive
                pred_class = pred['class']
                y_pred_all.append(pred_class)  # False positive prediction
                fp_per_class[pred_class] += 1

        # For each unmatched ground truth, count as a false negative
        for idx, gt in enumerate(groundtruths):
            if idx not in matched_gt:
                gt_class = gt['class']
                y_pred_all.append(-1)  # Add a -1 for unmatched ground truths (False Negative)
                fn_per_class[gt_class] += 1

    # Manually calculate precision, recall, and F1 score per class
    precision_per_class = {}
    recall_per_class = {}
    f1_per_class = {}

    for class_id in range(num_classes):
        tp = tp_per_class[class_id]
        fp = fp_per_class[class_id]
        fn = fn_per_class[class_id]

        # Precision, recall, and F1 score calculations
        precision = tp / (tp + fp) if (tp + fp) > 0 else 1
        recall = tp / (tp + fn) if (tp + fn) > 0 else 1
        f1 = (2 * precision * recall) / (precision + recall) if (precision + recall) > 0 else 0

        precision_per_class[class_id] = precision
        recall_per_class[class_id] = recall
        f1_per_class[class_id] = f1

    # # Print debug information about the lengths
    # print(f"Number of ground truths (y_true_all): {len(y_true_all)}")
    # print(f"Number of predictions (y_pred_all): {len(y_pred_all)}")
    # print(f"Number of unique ground truths: {len(set(y_true_all))}")
    # print(f"Number of unique predictions: {len(set(y_pred_all))}")
    # print(f"False positives per class: {dict(fp_per_class)}")
    # print(f"False negatives per class: {dict(fn_per_class)}")
    # print(f"True positives per class: {dict(tp_per_class)}")
    # #print(f"Confusions per class: {confusion_per_class_pair}")

    # Return metrics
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
        # Run evaluation for the current threshold
        results = evaluate(pred_folder, gt_folder, threshold, num_classes)
        
        # Extract the precision, recall, and F1 score for each class (per threshold)
        precision_per_class = results['precision_per_class']
        recall_per_class = results['recall_per_class']
        f1_per_class = results['f1_per_class']

        # Compute macro average precision, recall, and F1 score
        macro_precision = np.mean(list(precision_per_class.values()))
        macro_recall = np.mean(list(recall_per_class.values()))

        macro_f1 = (2 * macro_precision * macro_recall) / (macro_precision + macro_recall) if (macro_precision + macro_recall) > 0 else 0

        #macro_f1 = np.mean(list(f1_per_class.values()))

        # Compute mAP
        # COde here

        # Store the results for the current threshold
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
        f1 = round(scores['macro_f1'], 3)  # Use macro_f1 for overall F1 score
        if f1 > best_f1 or (f1 == best_f1 and (best_thresh is None or t < best_thresh)):
            best_f1 = f1
            best_thresh = t
    return best_thresh

def compute_ap(recall, precision):
    # Convert to lists so we can modify them
    recall = list(recall)
    precision = list(precision)
    
    # Sort by recall
    recall, precision = zip(*sorted(zip(recall, precision)))
    recall = list(recall)
    precision = list(precision)

    # Interpolate precision to make it non-increasing
    for i in range(len(precision) - 2, -1, -1):
        precision[i] = max(precision[i], precision[i + 1])

    # Integrate using the trapezoidal rule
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

    cm = np.zeros((len(class_names), len(class_names)), dtype=int)
    for gt_class, pred_dict in confusion_per_class_pair.items():
        for pred_class, count in pred_dict.items():
            cm[gt_class][pred_class] += count

    for class_id in range(len(class_names)):
        cm[class_id][class_id] += tp.get(class_id, 0)

    matrix = np.zeros((len(class_names) + 1, len(class_names) + 1), dtype=int)
    matrix[:-1, :-1] = cm
    for i in range(len(class_names)):
        matrix[i, -1] = fp.get(i, 0)
        matrix[-1, i] = fn.get(i, 0)

    final_labels = class_names + ["FN"]
    full_col_labels = class_names + ["FP"]
    df_cm = pd.DataFrame(matrix, index=final_labels, columns=full_col_labels)

    norm_cm = df_cm.copy()
    for i in range(len(class_names)):
        col_sum = df_cm.iloc[:, i].sum()
        total = col_sum + df_cm.iloc[i, -1]
        if total != 0:
            norm_cm.iloc[:, i] = df_cm.iloc[:, i] / total
            norm_cm.iloc[i, -1] = df_cm.iloc[i, -1] / total
        else:
            norm_cm.iloc[:, i] = 0
            norm_cm.iloc[i, -1] = 0

    # 🔹 Plot 1: Metrics Plot
    fig1, ax1 = plt.subplots(figsize=(12, 6))
    ax1.plot(thresholds, precisions, label='Precision', marker='.', linewidth=2.5)
    ax1.plot(thresholds, recalls, label='Recall', marker='.', linewidth=2.5)
    ax1.plot(thresholds, f1s, label='F1 Score', marker='.', linewidth=2.5)
    ax1.axvline(x=best_thresh, color='red', label='Best Threshold', linewidth=2.5, linestyle='--')
    ax1.set_xlabel('Confidence Threshold', fontsize=20)
    ax1.set_ylabel('Score', fontsize=20)
    #ax1.set_title('Precision, Recall, and F1 vs Threshold', fontsize=30)
    ax1.legend(fontsize=14)
    ax1.grid(True)
    props = dict(boxstyle='round,pad=0.4', facecolor='lightyellow', edgecolor='black', alpha=0.9)
    ax1.text(0.95, 0.02, f"mAP: {mAP_estimate:.3f}", transform=ax1.transAxes,
             fontsize=15, verticalalignment='bottom', horizontalalignment='right', bbox=props)
    fig1.tight_layout()
    fig1.savefig('/mnt/Internal/01_PhD/22_AIMAS/11_Figures/AIMAS_metrics_plot.png', dpi=300, bbox_inches='tight')

    # 🔹 Plot 2: Confusion Matrix
    # Custom color range
    cmap = LinearSegmentedColormap.from_list('white_to_red', ['white', 'darkblue'])

    fig2, ax2 = plt.subplots(figsize=(12, 10))
    sns.heatmap(norm_cm, annot=df_cm, fmt='.0f', cmap=cmap,
                square=True, cbar_kws={'label': ' '}, ax=ax2)
    #ax2.set_title("Confusion Matrix", fontsize=30)
    ax2.set_xlabel("Predicted", fontsize=20)
    ax2.set_ylabel("Ground Truth", fontsize=20)
    ax2.set_xticks(np.arange(len(full_col_labels)) + 0.5)
    ax2.set_xticklabels(full_col_labels, rotation=90, fontsize=15)
    ax2.set_yticks(np.arange(len(final_labels)) + 0.5)
    ax2.set_yticklabels(final_labels, fontsize=15)
    fig2.tight_layout()
    fig2.savefig('/mnt/Internal/01_PhD/22_AIMAS/11_Figures/AIMAS_confusion_matrix_plot.png', dpi=300, bbox_inches='tight')

    # 🔹 Plot 3: Precision Recall Curve
    # print(precisions)
    # print(recalls)
    fig3, ax3 = plt.subplots(figsize=(12, 10))
    ax3.plot(recalls, precisions, label=' ', marker='o', linewidth=2.5)
    ax3.set_title("Precision-Recall Curve", fontsize=30)
    ax3.set_xlabel("Recall", fontsize=20)
    ax3.set_ylabel("Precision", fontsize=20)
    fig3.tight_layout()
    fig3.savefig('/mnt/Internal/01_PhD/22_AIMAS/11_Figures/AIMAS_precision_recall_curve.png', dpi=300, bbox_inches='tight')

    plt.show()

if __name__ == "__main__":
    pred_folder = 'predictions_test'
    gt_folder = 'groundtruth_test'
    class_file = 'classes.txt'

    class_names = load_classes(class_file)
    results = run_all_thresholds(pred_folder, gt_folder, len(class_names))
    best_thresh = get_best_threshold(results)
    best_result = results[best_thresh]
    print(f"\n✅ Best Threshold: {best_thresh:.2f} (F1: {round(best_result['macro_f1'], 2)})")
    plot_all(results, best_result, class_names, best_thresh)