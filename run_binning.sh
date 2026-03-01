#!/bin/bash
# =============================================================
# run_binning.sh - MetaWRAP Binning Wrapper
# Menjalankan binning secara sequential untuk semua sampel.
# =============================================================

set -euo pipefail

ASSEMBLY_DIR=""
READS_DIR=""
OUTPUT_DIR=""
THREADS=12
LOG_FILE=""
BINNERS=""
READ1_PATTERN=""
READ2_PATTERN=""

usage() {
    echo "Penggunaan: $0 [opsi]"
    echo ""
    echo "Opsi wajib:"
    echo "  --assembly-dir DIR    Folder hasil assembly (berisi subfolder tiap sampel)"
    echo "                        atau path langsung ke satu file .fasta/.fa"
    echo "  --reads-dir DIR       Folder berisi pasangan reads"
    echo "  --output-dir DIR      Folder output binning"
    echo ""
    echo "Opsi opsional:"
    echo "  --read1-pattern STR   Suffix/pattern untuk file R1 (default: '_1.fastq')"
    echo "                        Contoh: '_R1.fastq.gz', '_1.fastq.gz', '_r1.fq'"
    echo "  --read2-pattern STR   Suffix/pattern untuk file R2 (default: otomatis dari R1)"
    echo "  --binners LIST        Pilihan binner, pisahkan spasi (default: metabat2 maxbin2 concoct)"
    echo "                        Contoh: --binners 'metabat2 maxbin2'"
    echo "  --threads N           Jumlah thread (default: 12)"
    echo "  --log-file FILE       Path file log (default: <output-dir>/binning.log)"
    echo "  -h, --help            Tampilkan bantuan ini"
    echo ""
    echo "Contoh:"
    echo "  $0 --assembly-dir ./assembly_out --reads-dir ./reads --output-dir ./bins_out"
    echo "  $0 --assembly-dir ./assembly_out --reads-dir ./reads --output-dir ./bins_out --read1-pattern '_R1.fastq.gz'"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --assembly-dir)  ASSEMBLY_DIR="$2"; shift 2 ;;
        --reads-dir)     READS_DIR="$2"; shift 2 ;;
        --output-dir)    OUTPUT_DIR="$2"; shift 2 ;;
        --threads)       THREADS="$2"; shift 2 ;;
        --binners)       BINNERS="$2"; shift 2 ;;
        --log-file)      LOG_FILE="$2"; shift 2 ;;
        --read1-pattern) READ1_PATTERN="$2"; shift 2 ;;
        --read2-pattern) READ2_PATTERN="$2"; shift 2 ;;
        -h|--help)       usage ;;
        *) echo "❌ Opsi tidak dikenal: $1"; usage ;;
    esac
done

[[ -z "$ASSEMBLY_DIR" ]] && { echo "❌ --assembly-dir wajib diisi"; usage; }
[[ -z "$READS_DIR" ]] && { echo "❌ --reads-dir wajib diisi"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo "❌ --output-dir wajib diisi"; usage; }
[[ ! -d "$ASSEMBLY_DIR" ]] && { echo "❌ assembly-dir tidak ditemukan: $ASSEMBLY_DIR"; exit 1; }
[[ ! -d "$READS_DIR" ]] && { echo "❌ reads-dir tidak ditemukan: $READS_DIR"; exit 1; }

# Default binners
BINNERS="${BINNERS:-metabat2 maxbin2 concoct}"

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${LOG_FILE:-${OUTPUT_DIR}/binning.log}"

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

# Build binner flags
BINNER_FLAGS=""
for b in $BINNERS; do
    BINNER_FLAGS="$BINNER_FLAGS --${b}"
done

# Cari semua final_assembly.fasta di dalam subdirektori assembly_dir
mapfile -t ASSEMBLY_FILES < <(find "$ASSEMBLY_DIR" -name "final_assembly.fasta" | sort)

[[ ${#ASSEMBLY_FILES[@]} -eq 0 ]] && { echo "❌ Tidak ada final_assembly.fasta ditemukan di $ASSEMBLY_DIR"; exit 1; }

echo "========================================" | tee -a "$LOG_FILE"
echo "  MetaWRAP Binning - $(date)"            | tee -a "$LOG_FILE"
echo "  Binners   : $BINNERS"                  | tee -a "$LOG_FILE"
echo "  Assembly  : $ASSEMBLY_DIR"             | tee -a "$LOG_FILE"
echo "  Reads     : $READS_DIR"                | tee -a "$LOG_FILE"
echo "  Output    : $OUTPUT_DIR"               | tee -a "$LOG_FILE"
echo "  Read1 pattern: *${READ1_PATTERN}"      | tee -a "$LOG_FILE"
echo "  Read2 pattern: *${READ2_PATTERN}"      | tee -a "$LOG_FILE"
echo "========================================" | tee -a "$LOG_FILE"

for ASSEMBLY_FASTA in "${ASSEMBLY_FILES[@]}"; do
    SAMPLE_DIR=$(dirname "$ASSEMBLY_FASTA")
    SAMPLE=$(basename "$SAMPLE_DIR")

    # Cari R1 yang cocok berdasarkan identifier sampel + pattern
    SAMPLE_ID="${SAMPLE%%_*}"
    READ1=$(find "$READS_DIR" -maxdepth 1 -name "*${SAMPLE_ID}*${READ1_PATTERN}" 2>/dev/null | head -1)

    if [[ -z "$READ1" ]]; then
        echo "⚠️  Reads (pattern: *${SAMPLE_ID}*${READ1_PATTERN}) tidak ditemukan di $READS_DIR, dilewati." | tee -a "$LOG_FILE"
        echo "   Pastikan nama folder assembly mengandung identifier yang sama dengan nama file reads." | tee -a "$LOG_FILE"
        continue
    fi

    READ2="${READ1/${READ1_PATTERN}/${READ2_PATTERN}}"

    SAMPLE_OUT="${OUTPUT_DIR}/${SAMPLE}_bins"

    echo "" | tee -a "$LOG_FILE"
    echo "========== $SAMPLE ==========" | tee -a "$LOG_FILE"
    START=$(date "+%Y-%m-%d %H:%M:%S")
    echo "Start: $START" | tee -a "$LOG_FILE"

    metawrap binning \
        -o "$SAMPLE_OUT" \
        -t "$THREADS" \
        -a "$ASSEMBLY_FASTA" \
        $BINNER_FLAGS \
        "$READ1" "$READ2"

    END=$(date "+%Y-%m-%d %H:%M:%S")
    log_execution "binning $SAMPLE" "$START" "$END"
    echo "✅ Selesai: $SAMPLE → $SAMPLE_OUT" | tee -a "$LOG_FILE"
done

echo "" | tee -a "$LOG_FILE"
echo "✅ Semua binning selesai. Log: $LOG_FILE"
