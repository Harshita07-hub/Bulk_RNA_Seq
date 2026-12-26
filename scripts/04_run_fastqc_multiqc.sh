#!/bin/bash
# Quality control of raw FASTQ files. Run from the project root.

mkdir -p fastqc_results multiqc_report

# Step 1: run FastQC on all FASTQ files
fastqc fastq/*.fastq.gz -o fastqc_results/ --threads 2

# Step 2: combine the FastQC reports with MultiQC
multiqc fastqc_results/ -o multiqc_report/
