# 09_deseq2_analysis.R
# Differential expression and pathway analysis: hypoxia vs normoxia
# in LNCaP and PC3 prostate cancer cells.
#
# Usage (from the project root): Rscript scripts/09_deseq2_analysis.R
#
# Input:   raw_counts.csv, with an ensembl_id column and one column per sample,
#          named CellLine_Condition_Replicate (for example LNCAP_Hypoxia_S1)
# Output:  tables in results/ and figures in figs/

suppressPackageStartupMessages({
  library(DESeq2)
  library(ggplot2)
  library(ggrepel)
  library(dplyr)
  library(pheatmap)
  library(clusterProfiler)
  library(msigdbr)
  library(org.Hs.eg.db)
  library(AnnotationDbi)
})

PADJ_CUTOFF <- 0.05
LFC_CUTOFF  <- 1

dir.create("results", showWarnings = FALSE)
dir.create("figs", showWarnings = FALSE)

# ---- 1. Load counts and build sample information ----
counts_matrix <- as.matrix(read.csv("raw_counts.csv", header = TRUE, row.names = "ensembl_id"))
split_names <- strsplit(colnames(counts_matrix), "_")
col_data <- data.frame(
  CellLine  = factor(sapply(split_names, `[`, 1)),
  Condition = factor(sapply(split_names, `[`, 2), levels = c("Normoxia", "Hypoxia")),
  Replicate = sapply(split_names, `[`, 3),
  row.names = colnames(counts_matrix)
)
stopifnot(!anyNA(col_data$Condition), all(c("LNCAP", "PC3") %in% col_data$CellLine))

# ---- 2. Differential expression ----
# Fits DESeq2 and returns the model together with an annotated results table.
run_deseq <- function(counts, col_data, design) {
  dds <- DESeqDataSetFromMatrix(countData = counts, colData = col_data, design = design)
  dds <- dds[rowSums(counts(dds)) > 10, ]
  dds <- DESeq(dds, quiet = TRUE)
  res <- as.data.frame(results(dds, contrast = c("Condition", "Hypoxia", "Normoxia"),
                               alpha = PADJ_CUTOFF))
  res$EnsemblID <- rownames(res)
  # Ensembl version suffixes (ENSG... .12) are removed before the lookup
  res$Gene.name <- unname(mapIds(org.Hs.eg.db, keys = sub("\\..*$", "", res$EnsemblID),
                                 column = "SYMBOL", keytype = "ENSEMBL", multiVals = "first"))
  list(dds = dds, res = res[!is.na(res$Gene.name), ])
}

get_significant <- function(res) {
  res %>%
    filter(!is.na(padj), padj < PADJ_CUTOFF, abs(log2FoldChange) > LFC_CUTOFF) %>%
    arrange(padj)
}

is_lncap <- col_data$CellLine == "LNCAP"
is_pc3   <- col_data$CellLine == "PC3"

# Combined model: average hypoxia effect, adjusted for cell line.
# Separate models: hypoxia effect within each cell line.
analyses <- list(
  combined = run_deseq(counts_matrix, col_data, ~ CellLine + Condition),
  LNCaP    = run_deseq(counts_matrix[, is_lncap], droplevels(col_data[is_lncap, ]), ~ Condition),
  PC3      = run_deseq(counts_matrix[, is_pc3],   droplevels(col_data[is_pc3, ]),   ~ Condition)
)

for (name in names(analyses)) {
  res <- analyses[[name]]$res
  sig <- get_significant(res)
  cat(sprintf("%s: %d genes tested, %d significant (%d up, %d down)\n", name, nrow(res),
              nrow(sig), sum(sig$log2FoldChange > 0), sum(sig$log2FoldChange < 0)))
  write.csv(res[order(res$padj), ], sprintf("results/deseq2_%s.csv", name), row.names = FALSE)
}

dds     <- analyses$combined$dds
res_all <- analyses$combined$res
sig_all <- get_significant(res_all)
vsd     <- vst(dds, blind = TRUE)

# ---- 3. PCA ----
pca_data <- plotPCA(vsd, intgroup = c("CellLine", "Condition"), returnData = TRUE)
percent_var <- round(100 * attr(pca_data, "percentVar"))
p_pca <- ggplot(pca_data, aes(PC1, PC2, color = Condition, shape = CellLine)) +
  geom_point(size = 4) +
  labs(title = "PCA: Global Gene Expression Patterns",
       x = paste0("PC1: ", percent_var[1], "% variance"),
       y = paste0("PC2: ", percent_var[2], "% variance")) +
  theme_minimal(base_size = 14)
ggsave("figs/pca_plot.png", p_pca, width = 7, height = 5, dpi = 200, bg = "white")

# ---- 4. Volcano plot ----
volcano <- res_all %>%
  filter(!is.na(padj)) %>%
  mutate(Significance = case_when(
    padj < PADJ_CUTOFF & log2FoldChange >  LFC_CUTOFF ~ "Up",
    padj < PADJ_CUTOFF & log2FoldChange < -LFC_CUTOFF ~ "Down",
    TRUE ~ "Not significant"))
top_labels <- bind_rows(
  sig_all %>% filter(log2FoldChange > 0) %>% head(15),
  sig_all %>% filter(log2FoldChange < 0) %>% head(15)
)
p_volcano <- ggplot(volcano, aes(log2FoldChange, -log10(padj))) +
  geom_point(aes(color = Significance), alpha = 0.6, size = 1.5) +
  geom_vline(xintercept = c(-LFC_CUTOFF, LFC_CUTOFF), linetype = "dotted") +
  geom_hline(yintercept = -log10(PADJ_CUTOFF), linetype = "dashed") +
  geom_text_repel(data = top_labels, aes(label = Gene.name), size = 3, max.overlaps = 50) +
  scale_color_manual(values = c(Up = "red", Down = "blue", "Not significant" = "grey")) +
  labs(title = "Hypoxia vs normoxia", x = "log2 fold change", y = "-log10 adjusted p-value") +
  theme_minimal(base_size = 14)
ggsave("figs/volcano_plot.png", p_volcano, width = 9, height = 6, dpi = 200, bg = "white")

# ---- 5. MA plot ----
png("figs/ma_plot.png", width = 1600, height = 1100, res = 200)
DESeq2::plotMA(results(dds, contrast = c("Condition", "Hypoxia", "Normoxia"), alpha = PADJ_CUTOFF),
               main = "Hypoxia vs normoxia")
dev.off()

# ---- 6. Heatmap of the top 50 genes ----
top50 <- head(sig_all, 50)
if (nrow(top50) >= 2) {
  # Rows are selected by Ensembl ID in the same order as top50,
  # so every gene name stays with its own expression values.
  mat <- assay(vsd)[top50$EnsemblID, ]
  rownames(mat) <- top50$Gene.name
  pheatmap(mat, scale = "row", clustering_distance_rows = "correlation",
           clustering_distance_cols = "correlation", clustering_method = "complete",
           annotation_col = col_data[, c("CellLine", "Condition")],
           fontsize_row = 7, main = "Top 50 DE genes",
           filename = "figs/heatmap_top50.png", width = 8, height = 9)
}

# ---- 7. Gene set enrichment analysis (Hallmark gene sets) ----
hallmark_sets <- msigdbr(species = "Homo sapiens", category = "H") %>%
  dplyr::select(gs_name, gene_symbol)

# Genes ranked by log2 fold change, one entry per gene symbol
make_ranked_list <- function(res) {
  res <- res %>%
    filter(!is.na(log2FoldChange)) %>%
    arrange(desc(baseMean)) %>%
    distinct(Gene.name, .keep_all = TRUE)
  sort(setNames(res$log2FoldChange, res$Gene.name), decreasing = TRUE)
}

plot_nes <- function(gsea_res, title) {
  df <- as.data.frame(gsea_res)
  df$pathway <- sub("HALLMARK_", "", df$ID)
  ggplot(df, aes(reorder(pathway, NES), NES, fill = NES > 0)) +
    geom_col() +
    coord_flip() +
    scale_fill_manual(values = c("TRUE" = "firebrick", "FALSE" = "steelblue"),
                      labels = c("TRUE" = "Hypoxia", "FALSE" = "Normoxia"), name = "Higher in") +
    labs(title = title, subtitle = "Hallmark pathways with adjusted p < 0.05",
         x = NULL, y = "Normalized enrichment score (NES)") +
    theme_minimal(base_size = 12)
}

# Each cell line is ranked with results from its own model.
for (name in names(analyses)) {
  set.seed(42)
  gsea_res <- GSEA(geneList = make_ranked_list(analyses[[name]]$res), TERM2GENE = hallmark_sets,
                   pvalueCutoff = 0.05, seed = TRUE, verbose = FALSE)
  write.csv(as.data.frame(gsea_res), sprintf("results/gsea_hallmark_%s.csv", name), row.names = FALSE)
  if (nrow(as.data.frame(gsea_res)) == 0) next
  ggsave(sprintf("figs/gsea_nes_%s.png", name), plot_nes(gsea_res, paste("Hypoxia response:", name)),
         width = 9, height = 6, dpi = 200, bg = "white")
}

# Package versions, for reproducibility
writeLines(capture.output(sessionInfo()), "results/session_info.txt")
cat("Analysis complete.\n")
