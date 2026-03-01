#!/bin/bash
# =============================================================
# run_refinement.sh - MetaWRAP Bin Refinement Wrapper
# Menjalankan bin_refinement secara sequential.
# =============================================================

set -euo pipefail

BINS_DIR=""
OUTPUT_DIR=""
THREADS=12
COMPLETENESS=70
CONTAMINATION=10
LOG_FILE=""

usage() {
    echo "Penggunaan: $0 [opsi]"
    echo ""
    echo "Opsi wajib:"
    echo "  --bins-dir DIR     Folder hasil binning (berisi subfolder tiap sampel)"
    echo "                     Setiap subfolder harus berisi metabat2_bins/, maxbin2_bins/, concoct_bins/"
    echo "  --output-dir DIR   Folder output refinement"
    echo ""
    echo "Opsi opsional:"
    echo "  --completeness N   Threshold completeness % (default: 70)"
    echo "  --contamination N  Threshold kontaminasi % (default: 10)"
    echo "  --threads N        Jumlah thread (default: 12)"
    echo "  --log-file FILE    Path file log (default: <output-dir>/refinement.log)"
    echo "  -h, --help         Tampilkan bantuan ini"
    echo ""
    echo "Contoh:"
    echo "  $0 --bins-dir ./bins_out --output-dir ./refinement_out"
    echo "  $0 --bins-dir ./bins_out --output-dir ./refinement_out --completeness 89 --contamination 6"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --bins-dir)      BINS_DIR="$2"; shift 2 ;;
        --output-dir)    OUTPUT_DIR="$2"; shift 2 ;;
        --threads)       THREADS="$2"; shift 2 ;;
        --completeness)  COMPLETENESS="$2"; shift 2 ;;
        --contamination) CONTAMINATION="$2"; shift 2 ;;
        --log-file)      LOG_FILE="$2"; shift 2 ;;
        -h|--help)       usage ;;
        *) echo "❌ Opsi tidak dikenal: $1"; usage ;;
    esac
done

[[ -z "$BINS_DIR" ]] && { echo "❌ --bins-dir wajib diisi"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo "❌ --output-dir wajib diisi"; usage; }
[[ ! -d "$BINS_DIR" ]] && { echo "❌ bins-dir tidak ditemukan: $BINS_DIR"; exit 1; }

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${LOG_FILE:-${OUTPUT_DIR}/refinement.log}"

log_execution() {
    local label="$1" start="$2" end="$3"
    local start_s end_s runtime hours minutes seconds
    start_s=$(date -d "$start" +%s)
    end_s=$(date -d "$end" +%s)
    runtime=$(( end_s - start_s ))
    hours=$(( runtime / 3600 ))
    minutes=$(( (runtime % 3600) / 60 ))
    seconds=$(( runtime % 60 ))
    {
        echo "Label    : $label"
        echo "Start    : $start"
        echo "End      : $end"
        echo "Duration : ${hours}j ${minutes}m ${seconds}d"
        echo "=============================="
    } >> "$LOG_FILE"
}

# Cari subfolder yang punya minimal satu dari metabat2_bins, maxbin2_bins, concoct_bins
mapfile -t SAMPLE_DIRS < <(
    find "$BINS_DIR" -mindepth 1 -maxdepth 1 -type d | while read -r d; do
        if find "$d" -maxdepth 1 -type d \( -name "metabat2_bins" -o -name "maxbin2_bins" -o -name "concoct_bins" \) | grep -q .; then
            echo "$d"
        fi
    done | sort
)

[[ ${#SAMPLE_DIRS[@]} -eq 0 ]] && { echo "❌ Tidak ada subfolder bins ditemukan di $BINS_DIR"; exit 1; }

echo "========================================" | tee -a "$LOG_FILE"
echo "  MetaWRAP Refinement - $(date)"         | tee -a "$LOG_FILE"
echo "  Completeness >= ${COMPLETENESS}%"      | tee -a "$LOG_FILE"
echo "  Contamination <= ${CONTAMINATION}%"    | tee -a "$LOG_FILE"
echo "  Bins Dir  : $BINS_DIR"                 | tee -a "$LOG_FILE"
echo "  Output    : $OUTPUT_DIR"               | tee -a "$LOG_FILE"
echo "========================================" | tee -a "$LOG_FILE"

for SAMPLE_DIR in "${SAMPLE_DIRS[@]}"; do
    SAMPLE=$(basename "$SAMPLE_DIR")
    SAMPLE_OUT="${OUTPUT_DIR}/${SAMPLE}_refinement"

    # Temukan bins yang tersedia
    BIN_FLAGS=""
    [[ -d "${SAMPLE_DIR}/metabat2_bins" ]] && BIN_FLAGS="$BIN_FLAGS -A ${SAMPLE_DIR}/metabat2_bins/"
    [[ -d "${SAMPLE_DIR}/maxbin2_bins" ]]  && BIN_FLAGS="$BIN_FLAGS -B ${SAMPLE_DIR}/maxbin2_bins/"
    [[ -d "${SAMPLE_DIR}/concoct_bins" ]]  && BIN_FLAGS="$BIN_FLAGS -C ${SAMPLE_DIR}/concoct_bins/"

    echo "" | tee -a "$LOG_FILE"
    echo "========== $SAMPLE ==========" | tee -a "$LOG_FILE"
    START=$(date "+%Y-%m-%d %H:%M:%S")
    echo "Start: $START" | tee -a "$LOG_FILE"

    metawrap bin_refinement \
        -o "$SAMPLE_OUT" \
        -t "$THREADS" \
        $BIN_FLAGS \
        -c "$COMPLETENESS" \
        -x "$CONTAMINATION"

    END=$(date "+%Y-%m-%d %H:%M:%S")
    log_execution "refinement $SAMPLE" "$START" "$END"
    echo "✅ Selesai: $SAMPLE → $SAMPLE_OUT" | tee -a "$LOG_FILE"
done

echo "" | tee -a "$LOG_FILE"
echo "✅ Semua refinement selesai. Log: $LOG_FILE"
