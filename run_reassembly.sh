#!/bin/bash
# =============================================================
# run_reassembly.sh - MetaWRAP Reassembly Wrapper
# Menjalankan reassemble_bins secara sequential.
# =============================================================

set -euo pipefail

REFINEMENT_DIR=""
READS_DIR=""
OUTPUT_DIR=""
THREADS=12
MEMORY=160
COMPLETENESS=70
CONTAMINATION=10
LOG_FILE=""
READ1_PATTERN=""
READ2_PATTERN=""

usage() {
    echo "Penggunaan: $0 [opsi]"
    echo ""
    echo "Opsi wajib:"
    echo "  --refinement-dir DIR  Folder hasil refinement (berisi subfolder tiap sampel)"
    echo "  --reads-dir DIR       Folder berisi pasangan reads"
    echo "  --output-dir DIR      Folder output reassembly"
    echo ""
    echo "Opsi opsional:"
    echo "  --read1-pattern STR   Suffix/pattern untuk file R1 (default: '_1.fastq')"
    echo "                        Contoh: '_R1.fastq.gz', '_1.fastq.gz', '_r1.fq'"
    echo "  --read2-pattern STR   Suffix/pattern untuk file R2 (default: otomatis dari R1)"
    echo "  --completeness N      Threshold completeness % (default: 70)"
    echo "  --contamination N     Threshold kontaminasi % (default: 10)"
    echo "  --memory MB           RAM yang digunakan (default: 160)"
    echo "  --threads N           Jumlah thread (default: 12)"
    echo "  --log-file FILE       Path file log (default: <output-dir>/reassembly.log)"
    echo "  -h, --help            Tampilkan bantuan ini"
    echo ""
    echo "Contoh:"
    echo "  $0 --refinement-dir ./refinement_out --reads-dir ./reads --output-dir ./reassembly_out"
    echo "  $0 --refinement-dir ./refinement_out --reads-dir ./reads --output-dir ./out --read1-pattern '_R1.fastq.gz'"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --refinement-dir)   REFINEMENT_DIR="$2"; shift 2 ;;
        --reads-dir)        READS_DIR="$2"; shift 2 ;;
        --output-dir)       OUTPUT_DIR="$2"; shift 2 ;;
        --threads)          THREADS="$2"; shift 2 ;;
        --memory)           MEMORY="$2"; shift 2 ;;
        --completeness)     COMPLETENESS="$2"; shift 2 ;;
        --contamination)    CONTAMINATION="$2"; shift 2 ;;
        --log-file)         LOG_FILE="$2"; shift 2 ;;
        --read1-pattern)    READ1_PATTERN="$2"; shift 2 ;;
        --read2-pattern)    READ2_PATTERN="$2"; shift 2 ;;
        -h|--help)          usage ;;
        *) echo "❌ Opsi tidak dikenal: $1"; usage ;;
    esac
done

[[ -z "$REFINEMENT_DIR" ]] && { echo "❌ --refinement-dir wajib diisi"; usage; }
[[ -z "$READS_DIR" ]] && { echo "❌ --reads-dir wajib diisi"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo "❌ --output-dir wajib diisi"; usage; }
[[ ! -d "$REFINEMENT_DIR" ]] && { echo "❌ refinement-dir tidak ditemukan: $REFINEMENT_DIR"; exit 1; }
[[ ! -d "$READS_DIR" ]] && { echo "❌ reads-dir tidak ditemukan: $READS_DIR"; exit 1; }

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${LOG_FILE:-${OUTPUT_DIR}/reassembly.log}"

# ---- Resolusi pattern reads ----
if [[ -z "$READ1_PATTERN" ]]; then
    READ1_PATTERN="_1.fastq"
fi
if [[ -z "$READ2_PATTERN" ]]; then
    READ2_PATTERN=$(echo "$READ1_PATTERN" | sed 's/_1\./_2./g; s/_R1\./_R2./g; s/_r1\./_r2./g; s/1\.fq/2.fq/g')
fi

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

# Cari subfolder refinement yang punya metawrap_*_bins
mapfile -t SAMPLE_DIRS < <(
    find "$REFINEMENT_DIR" -mindepth 1 -maxdepth 1 -type d | while read -r d; do
        if find "$d" -maxdepth 1 -type d -name "metawrap_*_bins" | grep -q .; then
            echo "$d"
        fi
    done | sort
)

[[ ${#SAMPLE_DIRS[@]} -eq 0 ]] && { echo "❌ Tidak ada subfolder metawrap_*_bins ditemukan di $REFINEMENT_DIR"; exit 1; }

echo "==========================================" | tee -a "$LOG_FILE"
echo "  MetaWRAP Reassembly - $(date)"           | tee -a "$LOG_FILE"
echo "  Completeness >= ${COMPLETENESS}%"        | tee -a "$LOG_FILE"
echo "  Contamination <= ${CONTAMINATION}%"      | tee -a "$LOG_FILE"
echo "  Refinement Dir: $REFINEMENT_DIR"         | tee -a "$LOG_FILE"
echo "  Reads Dir     : $READS_DIR"              | tee -a "$LOG_FILE"
echo "  Output        : $OUTPUT_DIR"             | tee -a "$LOG_FILE"
echo "  Read1 pattern : *${READ1_PATTERN}"       | tee -a "$LOG_FILE"
echo "  Read2 pattern : *${READ2_PATTERN}"       | tee -a "$LOG_FILE"
echo "==========================================" | tee -a "$LOG_FILE"

for SAMPLE_DIR in "${SAMPLE_DIRS[@]}"; do
    SAMPLE=$(basename "$SAMPLE_DIR")

    BINS_FOLDER=$(find "$SAMPLE_DIR" -maxdepth 1 -type d -name "metawrap_${COMPLETENESS}_${CONTAMINATION}_bins" 2>/dev/null | head -1)
    if [[ -z "$BINS_FOLDER" ]]; then
        BINS_FOLDER=$(find "$SAMPLE_DIR" -maxdepth 1 -type d -name "metawrap_*_bins" 2>/dev/null | head -1)
    fi

    if [[ -z "$BINS_FOLDER" ]]; then
        echo "⚠️  metawrap_*_bins tidak ditemukan di $SAMPLE_DIR, dilewati." | tee -a "$LOG_FILE"
        continue
    fi

    SAMPLE_ID="${SAMPLE%%_*}"
    READ1=$(find "$READS_DIR" -maxdepth 1 -name "*${SAMPLE_ID}*${READ1_PATTERN}" 2>/dev/null | head -1)

    if [[ -z "$READ1" ]]; then
        echo "⚠️  Reads (pattern: *${SAMPLE_ID}*${READ1_PATTERN}) tidak ditemukan di $READS_DIR, dilewati." | tee -a "$LOG_FILE"
        echo "   Pastikan nama folder mengandung identifier yang sama dengan nama file reads." | tee -a "$LOG_FILE"
        continue
    fi

    READ2="${READ1/${READ1_PATTERN}/${READ2_PATTERN}}"
    SAMPLE_OUT="${OUTPUT_DIR}/${SAMPLE}_reassembly"

    echo "" | tee -a "$LOG_FILE"
    echo "========== $SAMPLE ==========" | tee -a "$LOG_FILE"
    echo "  Bins: $BINS_FOLDER" | tee -a "$LOG_FILE"
    START=$(date "+%Y-%m-%d %H:%M:%S")
    echo "Start: $START" | tee -a "$LOG_FILE"

    metawrap reassemble_bins \
        -o "$SAMPLE_OUT" \
        -1 "$READ1" \
        -2 "$READ2" \
        -t "$THREADS" \
        -m "$MEMORY" \
        -c "$COMPLETENESS" \
        -x "$CONTAMINATION" \
        -b "$BINS_FOLDER"

    END=$(date "+%Y-%m-%d %H:%M:%S")
    log_execution "reassembly $SAMPLE" "$START" "$END"
    echo "✅ Selesai: $SAMPLE → $SAMPLE_OUT" | tee -a "$LOG_FILE"
done

echo "" | tee -a "$LOG_FILE"
echo "✅ Semua reassembly selesai. Log: $LOG_FILE"
