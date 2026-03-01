# metawrap-pipeline-wrap

Wrapper script Bash untuk menjalankan pipeline metagenomik menggunakan **MetaWRAP** secara sequential dan otomatis — dari assembly hingga reassembly — dengan logging durasi untuk setiap tahap.

> ⚠️ **Sebelum menggunakan repo ini**, pastikan MetaWRAP sudah terinstal di sistem kamu.
> Lihat panduan instalasi resmi di: **https://github.com/bxlab/metaWRAP**

---

## Deskripsi

Repo ini berisi 4 script Bash yang merupakan wrapper dari modul-modul MetaWRAP:

| Script | Modul MetaWRAP | Deskripsi |
|---|---|---|
| `run_assembly.sh` | `metawrap assembly` | Assembly metagenom dari raw reads |
| `run_binning.sh` | `metawrap binning` | Binning hasil assembly |
| `run_refinement.sh` | `metawrap bin_refinement` | Refinement bins |
| `run_reassembly.sh` | `metawrap reassemble_bins` | Reassembly bins hasil refinement |

Fitur utama:
- **Tidak ada hardcode** — semua path dan parameter diisi via argumen `--`
- **Sequential & antre otomatis** — semua sampel dalam folder input diproses satu per satu
- **Auto-deteksi sampel** — cukup kasih folder utama, script cari sendiri file/folder yang relevan
- **Logging durasi** — setiap tahap dicatat start, end, dan durasi ke file `.log`
- **Dua pilihan assembler** — MEGAHIT atau metaSPAdes via flag argumen

---

## Struktur Repo

```
metawrap-pipeline-wrap/
├── run_assembly.sh       # Step 1: Assembly
├── run_binning.sh        # Step 2: Binning
├── run_refinement.sh     # Step 3: Refinement
├── run_reassembly.sh     # Step 4: Reassembly
└── README.md
```

---

## Prasyarat

- MetaWRAP terinstal dan bisa dipanggil via `metawrap` di terminal
- Bash ≥ 4.0
- Sistem: Linux (Ubuntu/Debian direkomendasikan)

---

## Penggunaan

### Persiapan

Beri izin eksekusi dulu:
```bash
chmod +x run_assembly.sh run_binning.sh run_refinement.sh run_reassembly.sh
```

---

### Step 1 — Assembly

```bash
./run_assembly.sh \
  --assembler-megahit \
  --input-dir /data/clean_reads \
  --output-dir /data/assembly_out \
  --threads 12 \
  --memory 160
```

Atau pakai metaSPAdes:
```bash
./run_assembly.sh \
  --assembler-metaspades \
  --input-dir /data/clean_reads \
  --output-dir /data/assembly_out
```

**Format reads yang diharapkan di `--input-dir`:**
```
clean_reads/
├── sample1_1.fastq       # atau sample1_R1.fastq.gz, sample1_r1.fq, dll.
├── sample1_2.fastq
├── sample2_1.fastq
└── sample2_2.fastq
```

Script akan otomatis mendeteksi semua pasangan berdasarkan pattern yang kamu tentukan dan memprosesnya satu per satu. Jika `--read1-pattern` tidak diisi, default ke `_1.fastq`. `--read2-pattern` bisa dikosongkan dan akan diderive otomatis dari pattern R1 (misal `_R1.fastq.gz` → `_R2.fastq.gz`).

**Argumen lengkap:**
| Argumen | Wajib | Default | Deskripsi |
|---|---|---|---|
| `--assembler-megahit` | Ya* | - | Gunakan MEGAHIT |
| `--assembler-metaspades` | Ya* | - | Gunakan metaSPAdes |
| `--input-dir` | Ya | - | Folder reads |
| `--output-dir` | Ya | - | Folder output |
| `--read1-pattern` | Tidak | `_1.fastq` | Suffix/pattern file R1 (contoh: `_R1.fastq.gz`, `_r1.fq`) |
| `--read2-pattern` | Tidak | *(auto dari R1)* | Suffix/pattern file R2; jika kosong diderive otomatis |
| `--memory` | Tidak | 160 | RAM (MB) |
| `--threads` | Tidak | 12 | Jumlah thread |
| `--log-file` | Tidak | `<output-dir>/assembly.log` | Path file log |

*Pilih salah satu

---

### Step 2 — Binning

```bash
./run_binning.sh \
  --assembly-dir /data/assembly_out \
  --reads-dir /data/clean_reads \
  --output-dir /data/bins_out \
  --binners "metabat2 maxbin2 concoct"
```

Script mencari `final_assembly.fasta` di dalam subfolder `--assembly-dir` dan mencocokkan dengan reads di `--reads-dir` berdasarkan identifier sampel.

**Argumen lengkap:**
| Argumen | Wajib | Default | Deskripsi |
|---|---|---|---|
| `--assembly-dir` | Ya | - | Folder hasil assembly |
| `--reads-dir` | Ya | - | Folder reads |
| `--output-dir` | Ya | - | Folder output |
| `--read1-pattern` | Tidak | `_1.fastq` | Suffix/pattern file R1 |
| `--read2-pattern` | Tidak | *(auto dari R1)* | Suffix/pattern file R2 |
| `--binners` | Tidak | `metabat2 maxbin2 concoct` | Pilihan binner |
| `--threads` | Tidak | 12 | Jumlah thread |
| `--log-file` | Tidak | `<output-dir>/binning.log` | Path file log |

---

### Step 3 — Refinement

```bash
./run_refinement.sh \
  --bins-dir /data/bins_out \
  --output-dir /data/refinement_out \
  --completeness 89 \
  --contamination 6
```

Script mencari subfolder yang berisi `metabat2_bins/`, `maxbin2_bins/`, dan/atau `concoct_bins/` secara otomatis.

**Argumen lengkap:**
| Argumen | Wajib | Default | Deskripsi |
|---|---|---|---|
| `--bins-dir` | Ya | - | Folder hasil binning |
| `--output-dir` | Ya | - | Folder output |
| `--completeness` | Tidak | 70 | Threshold completeness (%) |
| `--contamination` | Tidak | 10 | Threshold kontaminasi (%) |
| `--threads` | Tidak | 12 | Jumlah thread |
| `--log-file` | Tidak | `<output-dir>/refinement.log` | Path file log |

---

### Step 4 — Reassembly

```bash
./run_reassembly.sh \
  --refinement-dir /data/refinement_out \
  --reads-dir /data/clean_reads \
  --output-dir /data/reassembly_out \
  --completeness 89 \
  --contamination 6
```

Script mencari folder `metawrap_*_bins` di dalam setiap subfolder `--refinement-dir` secara otomatis, diprioritaskan yang sesuai dengan nilai `--completeness` dan `--contamination`.

**Argumen lengkap:**
| Argumen | Wajib | Default | Deskripsi |
|---|---|---|---|
| `--refinement-dir` | Ya | - | Folder hasil refinement |
| `--reads-dir` | Ya | - | Folder reads |
| `--output-dir` | Ya | - | Folder output |
| `--read1-pattern` | Tidak | `_1.fastq` | Suffix/pattern file R1 |
| `--read2-pattern` | Tidak | *(auto dari R1)* | Suffix/pattern file R2 |
| `--completeness` | Tidak | 70 | Threshold completeness (%) |
| `--contamination` | Tidak | 10 | Threshold kontaminasi (%) |
| `--memory` | Tidak | 160 | RAM (MB) |
| `--threads` | Tidak | 12 | Jumlah thread |
| `--log-file` | Tidak | `<output-dir>/reassembly.log` | Path file log |

---

## Logging

Setiap script menghasilkan file `.log` di folder output (atau path yang dispesifikasi via `--log-file`). Contoh isi log:

```
========================================
  MetaWRAP Assembly - 2025-08-01 09:00:00
  Assembler : megahit
  Input Dir : /data/clean_reads
  Output Dir: /data/assembly_out
  Threads   : 12 | Memory: 160 MB
========================================

========== sample1 ==========
Start: 2025-08-01 09:00:05
Label    : assembly sample1 (megahit)
Start    : 2025-08-01 09:00:05
End      : 2025-08-01 11:23:42
Duration : 2j 23m 37d
==============================
✅ Selesai: sample1 → /data/assembly_out/sample1_megahit
```

---

## Contoh Alur Lengkap (MEGAHIT, reads format R1/R2)

```bash
# Step 1 - Assembly
./run_assembly.sh \
  --assembler-megahit \
  --input-dir /data/reads \
  --output-dir /data/01_assembly \
  --read1-pattern "_R1.fastq.gz"

# Step 2 - Binning
./run_binning.sh \
  --assembly-dir /data/01_assembly \
  --reads-dir /data/reads \
  --output-dir /data/02_bins \
  --read1-pattern "_R1.fastq.gz"

# Step 3 - Refinement (tidak butuh reads, tidak ada --read1-pattern)
./run_refinement.sh \
  --bins-dir /data/02_bins \
  --output-dir /data/03_refinement \
  --completeness 89 \
  --contamination 6

# Step 4 - Reassembly
./run_reassembly.sh \
  --refinement-dir /data/03_refinement \
  --reads-dir /data/reads \
  --output-dir /data/04_reassembly \
  --completeness 89 \
  --contamination 6 \
  --read1-pattern "_R1.fastq.gz"
```

---

## Tips

- Sesuaikan `--threads` dan `--memory` dengan kapasitas server yang kamu pakai.
- Karena setiap proses butuh resource besar, semua job dijalankan **sequential** (satu per satu) secara default — tidak ada paralelisasi antar sampel.
- Untuk menjalankan di background: `nohup ./run_assembly.sh [args] &`
- Untuk monitor progress: `tail -f /data/01_assembly/assembly.log`
