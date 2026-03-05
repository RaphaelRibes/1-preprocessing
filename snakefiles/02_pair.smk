configfile: "config/config.yaml"

# Define base directory for logs
BASE_LOG = config["log"]["pairing"].replace("pairing/","")

# Global wildcard extraction based on the raw dataset
(PREFIXES,) = glob_wildcards(config["input"]["fastq"] + "{prefix}_R1_001.fastq")
READS = ["R1", "R2"]

rule all:
    """
    Pairing (seqkit pair)
    =====================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/02_pair.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        -c 1 \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        expand(config["output"]["pairing"] + "{prefix}_{read}_001.fastq", prefix=PREFIXES, read=READS)

rule seqkit_pair:
    message:
        """--- Pairing on {wildcards.prefix} ---"""
    input:
        R1=config["input"]["fastq"] + "{prefix}_R1_001.fastq",
        R2=config["input"]["fastq"] + "{prefix}_R2_001.fastq"
    output:
        R1=config["output"]["pairing"] + "{prefix}_R1_001.fastq",
        R2=config["output"]["pairing"] + "{prefix}_R2_001.fastq"
    log:
        BASE_LOG + "pairing/{prefix}_pairing.log"
    params:
        outdir=lambda wildcards, output: os.path.dirname(output.R1)
    container:
        config["container"] + "seqkit.sif"
    resources:
        jobname="pair_{prefix}",
        mem_mb=4000,
    shell:
        """
        # Ensure the output directory exists
        mkdir -p {params.outdir}

        # Run seqkit pair with -u to optionally save unpaired reads
        seqkit pair -1 {input.R1} -2 {input.R2} -O {params.outdir} -u 2> {log}
        """
