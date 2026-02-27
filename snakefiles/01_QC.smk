configfile: "config/config.yaml" # 

# Global wildcard extraction based on the raw dataset
(SAMPLES,) = glob_wildcards(config["input"]["fastq"] + "E{sample}_seq3_R1_001.fastq.gz")

rule all:
    """
    Quality Control (Raw & Clean)
    =============================

    Execution
    ---------
    ```
    pixi run snakemake \
        -s snakefiles/01_QC.smk \
        --use-apptainer \
        --configfile config/config.yaml \ 
        -c 6
    ```
    """
    input:
        # Requesting both condition targets forces Snakemake to run the pipeline for both data states
        config["output"]["fastqc_raw"] + "multiqc_report.html",
        config["output"]["fastqc_clean"] + "multiqc_report.html"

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
        R1_html = config["output"]["fastqc_{condition}"] + "{sample}/E{sample}_seq3_R1_{suffix}_fastqc.html",
        R2_html = config["output"]["fastqc_{condition}"] + "{sample}/E{sample}_seq3_R2_{suffix}_fastqc.html",
        R1_zip  = config["output"]["fastqc_{condition}"] + "{sample}/E{sample}_seq3_R1_{suffix}_fastqc.zip",
        R2_zip  = config["output"]["fastqc_{condition}"] + "{sample}/E{sample}_seq3_R2_{suffix}_fastqc.zip"
    params:
        # Dynamically sets the output directory to isolate sample files as defined in cahierdelabo.md
        dir = lambda wildcards, output: os.path.dirname(output.R1_html),
        threads = config["threads"]
    log:
        config["log"]["fastqc_{condition}"] + "{sample}.log"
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
            [config["output"][f"fastqc_{wildcards.condition}"] + "{sample}/E{sample}_seq3_R1_{suffix}_fastqc.zip",
             config["output"][f"fastqc_{wildcards.condition}"] + "{sample}/E{sample}_seq3_R2_{suffix}_fastqc.zip"],
            sample=SAMPLES,
            suffix=get_fastqc_suffix(wildcards)
        )
    output:
        report = config["output"]["fastqc_{condition}"] + "multiqc_report.html"
    params:
        report_path = lambda wildcards, output: os.path.dirname(output.report)
    log:
        config["log"]["multiqc_{condition}"] + "multiqc.log"
    container:
        config["container"] + "multiqc.sif"
    shell:
        """
        multiqc {input} \
            -o {params.report_path} \
            2> {log}
        """