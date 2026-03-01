#!/bin/bash
# =============================================================
# run_assembly.sh - MetaWRAP Assembly Wrapper
# Menjalankan assembly secara sequential untuk semua sampel
# yang ditemukan di folder input.
# =============================================================

set -euo pipefail

# ---- Default values ----
ASSEMBLER=""
INPUT_DIR=""
OUTPUT_DIR=""
MEMORY=160
THREADS=12
LOG_FILE=""
READ1_PATTERN=""   # e.g. "_1.fastq" atau "_R1.fastq.gz"
READ2_PATTERN=""   # e.g. "_2.fastq" atau "_R2.fastq.gz"

usage() {
    echo "Penggunaan: $0 [opsi]"
    echo ""
    echo "Opsi wajib:"
    echo "  --assembler-megahit       Gunakan MEGAHIT sebagai assembler"
    echo "  --assembler-metaspades    Gunakan metaSPAdes sebagai assembler"
    echo "  --input-dir DIR           Folder berisi pasangan file reads"
    echo "  --output-dir DIR          Folder output assembly"
    echo ""
    echo "Opsi opsional:"
    echo "  --read1-pattern STR       Suffix/pattern untuk file R1 (default: '_1.fastq')"
    echo "                            Contoh: '_R1.fastq.gz', '_1.fastq.gz', '_r1.fq'"
    echo "  --read2-pattern STR       Suffix/pattern untuk file R2 (default: otomatis dari R1)"
    echo "                            Contoh: '_R2.fastq.gz' (jika R1 pakai '_R1.fastq.gz')"
    echo "  --memory MB               RAM yang digunakan (default: 160)"
    echo "  --threads N               Jumlah thread (default: 12)"
    echo "  --log-file FILE           Path file log (default: <output-dir>/assembly.log)"
    echo "  -h, --help                Tampilkan bantuan ini"
    echo ""
    echo "Contoh:"
    echo "  $0 --assembler-megahit --input-dir ./reads --output-dir ./assembly_out"
    echo "  $0 --assembler-megahit --input-dir ./reads --output-dir ./out --read1-pattern '_R1.fastq.gz'"
    echo "  $0 --assembler-metaspades --input-dir ./reads --output-dir ./out --read1-pattern '_r1.fq' --read2-pattern '_r2.fq'"
    exit 1
}

# ---- Parse argumen ----
while [[ $# -gt 0 ]]; do
    case "$1" in
        --assembler-megahit)    ASSEMBLER="--megahit"; shift ;;
        --assembler-metaspades) ASSEMBLER="--metaspades"; shift ;;
        --input-dir)       INPUT_DIR="$2"; shift 2 ;;
        --output-dir)      OUTPUT_DIR="$2"; shift 2 ;;
        --memory)          MEMORY="$2"; shift 2 ;;
        --threads)         THREADS="$2"; shift 2 ;;
        --log-file)        LOG_FILE="$2"; shift 2 ;;
        --read1-pattern)   READ1_PATTERN="$2"; shift 2 ;;
        --read2-pattern)   READ2_PATTERN="$2"; shift 2 ;;
        -h|--help)         usage ;;
        *) echo "❌ Opsi tidak dikenal: $1"; usage ;;
    esac
done

# ---- Validasi ----
[[ -z "$ASSEMBLER" ]] && { echo "❌ Pilih assembler: --assembler-megahit atau --assembler-metaspades"; usage; }
[[ -z "$INPUT_DIR" ]] && { echo "❌ --input-dir wajib diisi"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo "❌ --output-dir wajib diisi"; usage; }
[[ ! -d "$INPUT_DIR" ]] && { echo "❌ Input dir tidak ditemukan: $INPUT_DIR"; exit 1; }

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${LOG_FILE:-${OUTPUT_DIR}/assembly.log}"
ASSEMBLER_NAME="${ASSEMBLER/--/}"

# ---- Resolusi pattern reads ----
# Jika tidak diisi, pakai default _1.fastq; jika R1 diisi tapi R2 tidak, auto-derive R2
if [[ -z "$READ1_PATTERN" ]]; then
    READ1_PATTERN="_1.fastq"
fi
if [[ -z "$READ2_PATTERN" ]]; then
    # Auto-derive: ganti semua varian "1" → "2" dalam pattern
    READ2_PATTERN=$(echo "$READ1_PATTERN" | sed 's/_1\./_2./g; s/_R1\./_R2./g; s/_r1\./_r2./g; s/1\.fq/2.fq/g')

# ---- Logging helper ----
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

# ---- Cari pasangan reads ----
mapfile -t READ1_FILES < <(find "$INPUT_DIR" -maxdepth 1 -name "*_1.fastq" -o -name "*_1.fastq.gz" | sort)

[[ ${#READ1_FILES[@]} -eq 0 ]] && { echo "❌ Tidak ada file *_1.fastq ditemukan di $INPUT_DIR"; exit 1; }

fi

echo "  Read1 pattern: *${READ1_PATTERN}" | tee -a "$LOG_FILE"
echo "  Read2 pattern: *${READ2_PATTERN}" | tee -a "$LOG_FILE"

# ---- Cari file R1 berdasarkan pattern ----
mapfile -t READ1_FILES < <(find "$INPUT_DIR" -maxdepth 1 -name "*${READ1_PATTERN}" | sort)

[[ ${#READ1_FILES[@]} -eq 0 ]] && { echo "❌ Tidak ada file *${READ1_PATTERN} ditemukan di $INPUT_DIR"; exit 1; }

echo "========================================" | tee -a "$LOG_FILE"
echo "  MetaWRAP Assembly - $(date)"           | tee -a "$LOG_FILE"
echo "  Assembler : $ASSEMBLER_NAME"           | tee -a "$LOG_FILE"
echo "  Input Dir : $INPUT_DIR"                | tee -a "$LOG_FILE"
echo "  Output Dir: $OUTPUT_DIR"               | tee -a "$LOG_FILE"
echo "  Threads   : $THREADS | Memory: $MEMORY MB" | tee -a "$LOG_FILE"
echo "========================================" | tee -a "$LOG_FILE"

# ---- Loop tiap sampel ----
for READ1 in "${READ1_FILES[@]}"; do
    READ2="${READ1/${READ1_PATTERN}/${READ2_PATTERN}}"

    if [[ ! -f "$READ2" ]]; then
        echo "⚠️  Pasangan tidak ditemukan untuk: $READ1 (dicari: $READ2), dilewati." | tee -a "$LOG_FILE"
        continue
    fi

    SAMPLE=$(basename "$READ1" | sed "s/${READ1_PATTERN//./\\.}//")
    SAMPLE_OUT="${OUTPUT_DIR}/${SAMPLE}_${ASSEMBLER_NAME}"

    echo "" | tee -a "$LOG_FILE"
    echo "========== $SAMPLE ==========" | tee -a "$LOG_FILE"
    START=$(date "+%Y-%m-%d %H:%M:%S")
    echo "Start: $START" | tee -a "$LOG_FILE"

    metawrap assembly \
        -1 "$READ1" \
        -2 "$READ2" \
        -m "$MEMORY" \
        -t "$THREADS" \
        $ASSEMBLER \
        -o "$SAMPLE_OUT"

    END=$(date "+%Y-%m-%d %H:%M:%S")
    log_execution "assembly $SAMPLE ($ASSEMBLER_NAME)" "$START" "$END"
    echo "✅ Selesai: $SAMPLE → $SAMPLE_OUT" | tee -a "$LOG_FILE"
done

echo "" | tee -a "$LOG_FILE"
echo "✅ Semua assembly selesai. Log: $LOG_FILE"
