configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config["log"]["trim"].replace("trim/", "")

# Global wildcard extraction based on the raw dataset to maintain prefix consistency
(PREFIXES,) = glob_wildcards(config["output"]["decont"] + "{prefix}_R1_001_dedup_rmadap_decont.fastq")

rule all:
    """
    Trimming (fastp)
    ================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/04_trim.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        expand(config["output"]["trim"] + "{prefix}_R1_clean.fastq.gz", prefix=PREFIXES),
        expand(config["output"]["trim"] + "{prefix}_R2_clean.fastq.gz", prefix=PREFIXES)

rule fastp:
    message:
        """--- Trimming and filtering on {wildcards.prefix} ---"""
    input:
        r1=config["output"]["decont"] + "{prefix}_R1_001_dedup_rmadap_decont.fastq",
        r2=config["output"]["decont"] + "{prefix}_R2_001_dedup_rmadap_decont.fastq"
    output:
        r1=config["output"]["trim"] + "{prefix}_R1_clean.fastq",
        r2=config["output"]["trim"] + "{prefix}_R2_clean.fastq",
        html=config["output"]["trim"] + "reports/{prefix}_fastp.html",
        json=config["output"]["trim"] + "reports/{prefix}_fastp.json"
    params:
        trim = config["params"]["fastp"]["trim"],
        qual = config["params"]["fastp"]["qual"],
        min_length = config["params"]["fastp"]["min_length"]
    log:
        BASE_LOG + "trim/{prefix}_fastp.log"
    container:
        config["container"] + "fastp.sif"
    resources:
        jobname="fastp_{prefix}"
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
            --trim_poly_x --trim_poly_g \\
            --trim_front1 {params.trim} \\
            --trim_front2 {params.trim} \\
            --qualified_quality_phred {params.qual} \\
            --length_required {params.min_length} \\
            --html {output.html} \\
            --json {output.json} \\
            --thread {threads} \\
            2> {log}
        """