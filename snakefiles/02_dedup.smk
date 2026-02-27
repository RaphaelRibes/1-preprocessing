configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config["log"]["dedup"].replace("dedup/","")

# Global wildcard extraction based on the raw dataset
(PREFIXES,) = glob_wildcards(config["input"]["fastq"] + "{prefix}_R1_001.fastq.gz")
READS = ["R1", "R2"]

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
        """--- Deduplication on {wildcards.prefix} ({wildcards.read}) ---"""
    input:
        fastq=config["input"]["fastq"] + "{prefix}_{read}_001.fastq.gz"
    output:
        fastq=config["output"]["dedup"] + "{prefix}_{read}_001_dedup.fastq"
    log:
        BASE_LOG + "dedup/{prefix}_{read}_001_dedup.log"
    container:
        config["container"] + "fdedup.sif"
    resources:
        jobname = "dedup_{prefix}_{read}"
    shell:
        """
        # Ensure the output directory exists
        mkdir -p $(dirname {output.fastq})

        # Run fdedup
        fdedup -v {input.fastq} {output.fastq} 2> {log}
        """