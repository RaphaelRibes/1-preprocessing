configfile: "config/config.yaml" #

# Define base directories for wildcards
BASE_OUT = config["output"]["fastqc_raw"].replace("fastqc_raw/", "")
BASE_LOG = config["log"]["fastqc_raw"].replace("fastqc_raw/", "")
run_mode = config.get("mode", "raw")

# Global wildcard extraction based on the raw dataset
(SAMPLES,) = glob_wildcards(config["input"]["fastq"] + "E{sample}_seq3_R1_001.fastq.gz")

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
            "R1": config["input"]["fastq"] + f"E{wildcards.sample}_seq3_R1_001.fastq.gz",
            "R2": config["input"]["fastq"] + f"E{wildcards.sample}_seq3_R2_001.fastq.gz"
        }
    elif wildcards.condition == "clean":
        return {
            "R1": config["output"]["trim"] + f"E{wildcards.sample}_seq3_R1_clean.fastq.gz",
            "R2": config["output"]["trim"] + f"E{wildcards.sample}_seq3_R2_clean.fastq.gz"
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
        R1_html = BASE_OUT + "fastqc_{condition}/{sample}/E{sample}_seq3_R1_{suffix}_fastqc.html",
        R2_html = BASE_OUT + "fastqc_{condition}/{sample}/E{sample}_seq3_R2_{suffix}_fastqc.html",
        R1_zip  = BASE_OUT + "fastqc_{condition}/{sample}/E{sample}_seq3_R1_{suffix}_fastqc.zip",
        R2_zip  = BASE_OUT + "fastqc_{condition}/{sample}/E{sample}_seq3_R2_{suffix}_fastqc.zip"
    params:
        dir = lambda wildcards, output: os.path.dirname(output.R1_html),
        threads = config["params"]["fastqc"]["threads"]
    log:
        BASE_LOG + "fastqc_{condition}/{sample}_{suffix}.log"
    container:
        config["container"] + "fastqc.sif"
    shell:
        """
        mkdir -p {params.dir}
        fastqc {input.R1} {input.R2} \
                --threads {params.threads} \
                --outdir {params.dir} \
                2> {log}
        """

rule MultiQC:
    message:
        """--- MultiQC report ---"""
    input:
        lambda wildcards: expand(
            [BASE_OUT + f"fastqc_{wildcards.condition}/{{sample}}/E{{sample}}_seq3_R1_{{suffix}}_fastqc.zip",
             BASE_OUT + f"fastqc_{wildcards.condition}/{{sample}}/E{{sample}}_seq3_R2_{{suffix}}_fastqc.zip"],
            sample=SAMPLES,
            suffix=get_fastqc_suffix(wildcards)
        )
    output:
        report = BASE_OUT + "fastqc_{condition}/multiqc_report.html"
    params:
        report_path = lambda wildcards, output: os.path.dirname(output.report)
    log:
        BASE_LOG + "multiqc_{condition}/multiqc.log"
    container:
        config["container"] + "multiqc.sif"
    shell:
        """
        multiqc {input} \
            -o {params.report_path} \
            2> {log}
        """