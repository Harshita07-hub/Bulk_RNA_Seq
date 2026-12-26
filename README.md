# Transcriptional Response to Hypoxia in Prostate Cancer Cells (Bulk RNA-seq, GSE106305)

A bulk RNA-seq analysis of how two prostate cancer cell lines, LNCaP and PC3, respond to low oxygen. The project covers data download, quality control, differential expression with DESeq2 and pathway analysis.

## Highlights

- **Strong hypoxia response:** 911 genes were differentially expressed (adjusted p < 0.05 and |log2 fold change| > 1).
- **Expected biology recovered:** Hallmark Hypoxia and Glycolysis were the two most enriched pathways.
- **Cell line is the main source of variation:** it accounts for 99% of the variance on PC1, so it is included in the statistical model.

## Background

Solid tumors often contain regions with low oxygen (hypoxia). Cells adapt mainly through hypoxia-inducible factors such as HIF1α, which activate genes for glycolysis, blood vessel formation and survival. In prostate cancer, hypoxia is linked to aggressive disease.

LNCaP and PC3 represent different disease states. LNCaP cells express the androgen receptor (AR), while PC3 cells are AR-negative. Comparing them helps to separate the general hypoxia response from effects specific to one cell line.

## Dataset and study design

The data come from Guo et al. (2019), who studied the transcription factor ONECUT2 in neuroendocrine prostate cancer. This project uses only their control samples, so that differences reflect oxygen level and not changes in ONECUT2.

| Cell line | Control type | Normoxia | Hypoxia |
|---|---|---|---|
| LNCaP | Empty vector | 2 replicates | 2 replicates |
| PC3 | siCtrl | 2 replicates | 2 replicates |

**Source:** GEO accession [GSE106305](https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc=GSE106305). The eight samples correspond to 20 SRA runs.

## Methods

### 1. Data download and validation

**Download** (`01_download_sra_to_fastq.py`)<br>
The 20 runs were downloaded with `prefetch` and converted to FASTQ with `fastq-dump`.

**Validation** (`02_generate_srr_metadata.sh`, `03_fastq_sanity_checks.sh`)<br>
Run metadata were inspected with `vdb-dump`. FASTQ structure, read length (76 bp) and read counts were checked on selected runs.

### 2. Quality control and trimming

**Raw read quality** (`04_run_fastqc_multiqc.sh`)<br>
Read quality was assessed with FastQC and summarized with MultiQC.

**Merging runs** (`05_concatenate_fastq.sh`)<br>
Each LNCaP sample was sequenced across four runs. These are technical replicates, so they were merged into one file per biological sample. Treating them as separate samples would overstate the number of replicates.

**Trimming** (`06_trim_reads.sh`, `07_fastqc_trimmed.sh`)<br>
Trimmomatic 0.40 removed bases with a quality score below 10 from the 3' end of reads. FastQC was then repeated.

### 3. Alignment and gene counts

The GRCh38 HISAT2 index was downloaded with `08_download_hisat2_grch38.sh`. The alignment and counting commands are not included in this repository. The output of this step is the count table `raw_counts.csv`, which is the input for the next step.

### 4. Differential expression

(`09_deseq2_analysis.R`)

| Setting | Choice | Reason |
|---|---|---|
| Combined model | `~ CellLine + Condition` | Estimates the hypoxia effect while adjusting for the large difference between cell lines |
| PC3 model | `~ Condition` in PC3 samples only | Shows the hypoxia response within one cell line |
| Low-count filter | Total count above 10 | Removes genes with too little information |
| Significance | Adjusted p < 0.05 and \|log2 fold change\| > 1 | Requires statistical support and at least a two-fold change |

Variance-stabilized counts were used for the PCA and heatmap, because raw counts are dominated by highly expressed genes.

### 5. Pathway analysis

Gene set enrichment analysis (GSEA) was performed with clusterProfiler and the MSigDB Hallmark gene sets, with genes ranked by log2 fold change. GSEA uses the full ranked list, so it can detect coordinated changes in a pathway even when individual genes change only slightly.

## Results

### Sample-level variation

![PCA of all samples](figs/pca_plot.png)

PC1 (99% of the variance) separates LNCaP from PC3. PC2 (1%) separates hypoxia from normoxia in both cell lines, and replicates group closely together.

### Differential expression

<img width="800" alt="Volcano plot, hypoxia vs normoxia" src="https://github.com/user-attachments/assets/4183494c-4075-49c3-90b9-6cc0a8f162fe" />

The combined model identified 911 differentially expressed genes. The 50 most significant include many known hypoxia-responsive genes:

| Function | Genes |
|---|---|
| Glycolysis and glucose uptake | *PFKFB3, PFKFB4, PDK1, LDHA, PGK1, HK1, HK2, SLC2A1* |
| pH balance and matrix remodeling | *CA9, P4HA1, LOX* |
| Mitophagy and stress response | *BNIP3, BNIP3L, NDRG1* |
| Transcriptional and epigenetic regulation | *BHLHE40, CITED2, KDM3A* |

<img width="800" alt="MA plot, hypoxia vs normoxia" src="https://github.com/user-attachments/assets/ebe8a7a2-c0df-439a-8c5b-d77ff144069d" />

In the MA plot, most genes lie close to zero across the expression range, as expected after normalization.

### Pathway enrichment

A positive normalized enrichment score (NES) means higher expression in hypoxia. Values are read from the plots below and are approximate.

| Hallmark pathway | Combined NES | PC3 NES |
|---|---|---|
| Hypoxia | 2.8 | 2.8 |
| Glycolysis | 2.3 | 2.3 |
| mTORC1 signaling | 1.7 | 1.8 |
| Epithelial-mesenchymal transition | 1.8 | 1.7 |
| TNFα signaling via NF-κB | 1.5 | 1.5 |
| MYC targets V2 | -1.8 | -2.1 |
| Interferon alpha response | -2.3 | -1.7 |
| Interferon gamma response | -2.0 | -1.5 |

**Combined analysis** (the plot title says LNCaP, but the ranking came from the combined model):

![GSEA results, combined model](figs/gsea_nes_combined.png)

**PC3 only:**

![GSEA results, PC3](figs/gsea_nes_PC3.png)

- **Metabolism:** enrichment of Hypoxia and Glycolysis agrees with the increase in genes such as *PDK1*, *LDHA* and *PGK1*. This is consistent with a shift from oxidative metabolism to glycolysis.
- **Growth and immune signaling:** MYC targets and interferon responses were lower in hypoxia.
- **Androgen response:** this pathway was positively enriched in the combined analysis (NES about 1.7). Because PC3 cells are AR-negative, this needs to be examined in LNCaP alone.

## Limitations

- **Two replicates per group:** this limits power and makes variance estimates less certain.
- **Expression only:** RNA levels do not directly show protein levels or pathway activity.
- **Cell lines:** results from two cell lines may not represent patient tumors.
- **Different controls:** LNCaP and PC3 used different control treatments, so differences between cell lines are not purely biological.

## Reproducibility note

The results shown here were produced with an earlier version of the analysis script. The original count table is no longer available, so they have not been regenerated with the current version.

`09_deseq2_analysis.R` has since been revised: it adds a separate LNCaP model and corrects the gene labels in the heatmap. It was checked with simulated counts, except for the GSEA step. To reproduce the analysis, the count table must be rebuilt from the public data in GSE106305.

## Future work

- Analyse LNCaP separately, to examine the androgen response in AR-positive cells.
- Test directly whether the hypoxia response differs between cell lines, using an interaction term.

## Running the analysis

1. Run all commands from the project root. Scripts `01`, `02` and `05` expect the project at `~/Bulk_RNA_Seq`.
2. Run the scripts in numerical order. Script `06` expects Trimmomatic in `~/Downloads/Trimmomatic-0.40/`.
3. Place `raw_counts.csv` in the project root. It needs an `ensembl_id` column and one column per sample, such as `LNCAP_Hypoxia_S1`.
4. Run the main analysis:

   ```bash
   Rscript scripts/09_deseq2_analysis.R
   ```

| Purpose | Tools |
|---|---|
| Data download | SRA Toolkit |
| Quality control and trimming | FastQC, MultiQC, Trimmomatic 0.40 |
| Differential expression | DESeq2 |
| Pathway analysis | clusterProfiler, msigdbr, org.Hs.eg.db |
| Visualization | ggplot2, ggrepel, pheatmap |

## Repository structure

```text
├── analysis/   SRA run metadata
├── figs/       Figures
└── scripts/    Analysis scripts in run order
```

Raw sequencing files and the count table are not included in this repository.

## Reference

Guo H, et al. ONECUT2 is a driver of neuroendocrine prostate cancer. *Nature Communications* 2019;10:278. [doi:10.1038/s41467-018-08133-6](https://doi.org/10.1038/s41467-018-08133-6)
