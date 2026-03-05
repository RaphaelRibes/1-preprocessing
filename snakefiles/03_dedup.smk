configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config["log"]["dedup"].replace("dedup/","")

# Global wildcard extraction based on the raw dataset
(PREFIXES,) = glob_wildcards(config["input"]["fastq"] + "{prefix}_R1_001.fastq")
READS = ["R1", "R2"]


def calculate_fdedup_memory(wildcards, input):
    """
    Calculates required memory based on file size and compression status.
    Assumes paired or single-end reads where all inputs share the same extension.
    """
    # Snakemake's input[0] gets the first file path
    first_file = str(input[0])

    # Check if the file is compressed
    if first_file.endswith(".gz"):
        # Compressed: input size / 2
        calculated_mem = int(input.size_mb / 2)
    else:
        # Uncompressed: input size / 8
        calculated_mem = int(input.size_mb / 8)

    # Ensure a minimum of 1000 MB (1 GB) is always requested to prevent Slurm errors on tiny test files
    return max(1000,calculated_mem)

rule all:
    """
    Deduplication (fdedup)
    ======================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/02_dedup.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        -c 1 \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        expand(config["output"]["dedup"] + "{prefix}_{read}_001_dedup.fastq", prefix=PREFIXES, read=READS)

rule fdedup:
    message:
        """--- Deduplication on {wildcards.prefix} (PE) ---"""
    input:
        R1=config["output"]["pairing"] + "{prefix}_R1_001.fastq",
        R2=config["output"]["pairing"] + "{prefix}_R2_001.fastq"
    output:
        R1=config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq",
        R2=config["output"]["dedup"] + "{prefix}_R2_001_dedup.fastq"
    log:
        BASE_LOG + "dedup/{prefix}_dedup.log"
    container:
        config["container"] + "fdedup.sif"
    resources:
        jobname = "dedup_{prefix}",
        mem_mb = calculate_fdedup_memory
    shell:
        """
        # Ensure the output directory exists
        mkdir -p $(dirname {output.R1})

        # Run fdedup
        fdedup -v -1 {input.R1} -2 {input.R2} -o {output.R1} -p {output.R2} 2> {log}
        """