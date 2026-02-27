configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config.get("log",{}).get("decont","outputs/logs/decont/").replace("decont/","")

# Global wildcard extraction based on the deduplicated dataset
(PREFIXES,) = glob_wildcards(config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq")

rule all:
    """
    Decontamination (Kraken2)
    =========================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/03_decont.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        expand(config["output"]["decont"] + "{prefix}_R1_001_dedup_decont.fastq", prefix=PREFIXES),
        expand(config["output"]["decont"] + "{prefix}_R2_001_dedup_decont.fastq", prefix=PREFIXES)

rule kraken2:
    message:
        """--- Decontamination on {wildcards.prefix} ---"""
    input:
        r1=config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq",
        r2=config["output"]["dedup"] + "{prefix}_R2_001_dedup.fastq"
    output:
        # Kraken2 generates both R1 and R2 simultaneously using the '#' template
        r1=config["output"]["decont"] + "{prefix}_R1_001_dedup_decont.fastq",
        r2=config["output"]["decont"] + "{prefix}_R2_001_dedup_decont.fastq",
        report=config["output"]["decont"] + "reports/{prefix}_report.txt"
    params:
        db=config["databases"]["kraken2"],
        # Kraken2 requires the '#' character to define where the 1 and 2 go for paired reads
        unclass_template=config["output"]["decont"] + "{prefix}_R#_001_dedup_decont.fastq"
    resources:
        jobname="kraken2_{prefix}",
        mem_mb=6000
    threads: 3
    log:
        BASE_LOG + "decont/{prefix}_kraken2.log"
    container:
        config["container"] + "kraken2.sif"
    shell:
        """
        # Ensure the report directory exists
        mkdir -p $(dirname {output.report})

        kraken2 \\
            --db {params.db} \\
            --paired \\
            --threads {threads} \\
            --quick \\
            --use-names \\
            --report {output.report} \\
            --unclassified-out "{params.unclass_template}" \\
            --output - \\
            {input.r1} {input.r2} 2> {log}
        """