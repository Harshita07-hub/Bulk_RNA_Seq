#!/bin/bash
# Trim the eight sample-level FASTQ files with Trimmomatic.
# Run from the project root, after 05_concatenate_fastq.sh.

TRIMMOMATIC=~/Downloads/Trimmomatic-0.40/trimmomatic-0.40.jar

# This pattern matches LNCAP_*_S1/S2 and PC3_*_S1/S2 only, so raw SRR files
# and files that are already trimmed are not processed.
for file in fastq/*_S[12].fastq.gz
do
    base=$(basename "$file" .fastq.gz)

    java -jar "$TRIMMOMATIC" \
        SE -threads 2 -phred33 \
        "$file" \
        "fastq/${base}_trimmed.fastq.gz" \
        TRAILING:10
done
