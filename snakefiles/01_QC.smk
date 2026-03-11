configfile: "config/config.yaml"

# Define base directories for wildcards
run_mode = config.get("mode", "raw")
BASE_OUT = config["output"]["fastqc_raw"] if run_mode == "raw" else config["output"]["fastqc_clean"]
BASE_LOG = config["log"]["fastqc_raw"] if run_mode == "raw" else config["log"]["fastqc_clean"]

# Global wildcard extraction based on the raw dataset
# Remplacement de l'extraction stricte par un préfixe global
(PREFIXES,) = glob_wildcards(config["input"]["fastq"] + "{prefix}_R1_001.fastq")

rule all:
    """
    Quality Control (Raw & Clean)
    =============================

    Execution
    ---------
    ```
    PYTHONNOUSERSITE=1 pixi run snakemake \
        -s snakefiles/01_QC.smk \
        --use-apptainer \
        --configfile config/config.yaml \
        --profile config/slurm-profile/ \
        -c 6 --config mode=[raw,clean] \
        --apptainer-args "--bind /scratch/users/USER/1-preprocessing --bind /scratch/projects/DATA"
    ```
    """
    input:
        config["output"][f"fastqc_{run_mode}"] + "multiqc_report.html"

# Helper function to dynamically map the correct input files based on the {condition} wildcard
def get_fastqc_inputs(wildcards):
    if wildcards.condition == "raw":
        return {
            "R1": config["input"]["fastq"] + f"{wildcards.prefix}_R1_001.fastq",
            "R2": config["input"]["fastq"] + f"{wildcards.prefix}_R2_001.fastq"
        }
    elif wildcards.condition == "clean":
        return {
            "R1": config["output"]["trim"] + f"{wildcards.prefix}_R1_clean.fastq",
            "R2": config["output"]["trim"] + f"{wildcards.prefix}_R2_clean.fastq"
        }

# Helper function to predict the FastQC output filename suffixes
def get_fastqc_suffix(wildcards):
    return "001" if wildcards.condition == "raw" else "clean"

rule FastQC:
    message:
        """--- FastQC on {wildcards.condition} samples ---"""
    input:
        unpack(get_fastqc_inputs)
    output:
        # Adaptation des chemins de sortie pour utiliser {prefix}
        R1_html = BASE_OUT + "fastqc_{condition}/{prefix}/{prefix}_R1_{suffix}_fastqc.html",
        R2_html = BASE_OUT + "fastqc_{condition}/{prefix}/{prefix}_R2_{suffix}_fastqc.html",
        R1_zip  = BASE_OUT + "fastqc_{condition}/{prefix}/{prefix}_R1_{suffix}_fastqc.zip",
        R2_zip  = BASE_OUT + "fastqc_{condition}/{prefix}/{prefix}_R2_{suffix}_fastqc.zip"
    params:
        dir = lambda wildcards, output: os.path.dirname(output.R1_html),
    log:
        os.path.join(BASE_LOG,  "{prefix}_{suffix}.log")
    container:
        config["container"] + "fastqc.sif"
    resources:
        jobname="fastQC_{prefix}",
        cpus=1,
        mem_mb=2000
    shell:
        """
        mkdir -p {params.dir}
        fastqc {input.R1} {input.R2} \
                --threads {resources.cpus} \
                --outdir {params.dir} \
                --memory {resources.mem_mb} \
                --dup_length 150 \
                2> {log}
        """

rule MultiQC:
    message:
        """--- MultiQC report ---"""
    input:
        # L'expand boucle maintenant sur PREFIXES au lieu de SAMPLES
        lambda wildcards: expand(
            [BASE_OUT + f"fastqc_{wildcards.condition}/{{prefix}}/{{prefix}}_R1_{{suffix}}_fastqc.zip",
             BASE_OUT + f"fastqc_{wildcards.condition}/{{prefix}}/{{prefix}}_R2_{{suffix}}_fastqc.zip"],
            prefix=PREFIXES,
            suffix=get_fastqc_suffix(wildcards)
        )
    output:
        report = BASE_OUT + "fastqc_{condition}/multiqc_report.html"
    params:
        report_path = lambda wildcards, output: os.path.dirname(output.report)
    log:
        os.path.join(BASE_LOG, "multiqc_report.log")
    container:
        config["container"] + "multiqc.sif"
    shell:
        """
        multiqc {input} \
            -o {params.report_path} \
            2> {log}
        """