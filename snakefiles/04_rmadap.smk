configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config["log"]["rmadap"].replace("rmadap/", "")

# Global wildcard extraction based on the dedup output
(PREFIXES,) = glob_wildcards(config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq")

rule all:
    """
    Adapter Removal (fastp)
    =======================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/04_rmadap.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        expand(config["output"]["rmadap"] + "{prefix}_R1_001_dedup_rmadap.fastq", prefix=PREFIXES),
        expand(config["output"]["rmadap"] + "{prefix}_R2_001_dedup_rmadap.fastq", prefix=PREFIXES)

rule fastp_rmadap:
    message:
        """--- Adapter removal on {wildcards.prefix} ---"""
    input:
        r1=config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq",
        r2=config["output"]["dedup"] + "{prefix}_R2_001_dedup.fastq"
    output:
        r1=config["output"]["rmadap"] + "{prefix}_R1_001_dedup_rmadap.fastq",
        r2=config["output"]["rmadap"] + "{prefix}_R2_001_dedup_rmadap.fastq",
        html=config["output"]["rmadap"] + "reports/{prefix}_rmadap.html",
        json=config["output"]["rmadap"] + "reports/{prefix}_rmadap.json"
    params:
        min_length = config["params"]["fastp"]["min_length"]
    log:
        BASE_LOG + "rmadap/{prefix}_rmadap.log"
    container:
        config["container"] + "fastp.sif"
    resources:
        jobname="rmadap_{prefix}"
    threads: 6
    shell:
        """
        # Ensure the report directory exists
        mkdir -p $(dirname {output.html})

        fastp \\
            --in1 {input.r1} \\
            --in2 {input.r2} \\
            --out1 {output.r1} \\
            --out2 {output.r2} \\
            --detect_adapter_for_pe \\
            --overrepresentation_analysis \\
            --length_required {params.min_length} \\
            --dont_eval_duplication \\
            --html {output.html} \\
            --json {output.json} \\
            --thread {threads} \\
            2> {log}
        """
