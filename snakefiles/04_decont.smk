configfile: "config/config.yaml"
import os

# Define base directory for logs
BASE_LOG = config.get("log",{}).get("decont","outputs/logs/decont/").replace("decont/","")

# Global wildcard extraction based on the deduplicated dataset
(PREFIXES,) = glob_wildcards(config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq")

rule all:
    input:
        expand(config["output"]["decont"] + "{prefix}_R1_001_dedup_decont.fastq", prefix=PREFIXES),
        expand(config["output"]["decont"] + "{prefix}_R2_001_dedup_decont.fastq", prefix=PREFIXES)

# 1. Checkpoint to dynamically split files
checkpoint split_fastq:
    input:
        r1=config["output"]["dedup"] + "{prefix}_R1_001_dedup.fastq",
        r2=config["output"]["dedup"] + "{prefix}_R2_001_dedup.fastq"
    output:
        out_dir=temp(directory(config["output"]["dedup"] + "{prefix}_chunks"))
    resources:
        cpus_per_task=4
    container:
        config["container"] + "seqkit.sif"
    shell:
        """
        mkdir -p {output.out_dir}
        # seqkit splits paired reads synchronously by amount (-s)
        seqkit split2 -j {resources.cpus_per_task} -s 10000000 -1 {input.r1} -2 {input.r2} -O {output.out_dir}
        """

# 2. Kraken2 rule acting on individual chunks
rule kraken2_chunk:
    input:
        r1=config["output"]["dedup"] + "{prefix}_chunks/{prefix}_R1_001_dedup.part_{chunk}.fastq",
        r2=config["output"]["dedup"] + "{prefix}_chunks/{prefix}_R2_001_dedup.part_{chunk}.fastq"
    output:
        r1=temp(config["output"]["decont"] + "chunks/{prefix}/{chunk}_R_1_decont.fastq"),
        r2=temp(config["output"]["decont"] + "chunks/{prefix}/{chunk}_R_2_decont.fastq"),
        report=config["output"]["decont"] + "chunks/{prefix}/{chunk}_report.txt"
    params:
        db=config["databases"]["kraken2"],
        unclass_template=config["output"]["decont"] + "chunks/{prefix}/{chunk}_R#_decont.fastq"
    resources:
        jobname="kraken2_{prefix}_{chunk}",
        cpus_per_task=8,
        mem_mb=6000
    log:
        BASE_LOG + "decont/{prefix}_{chunk}_kraken2.log"
    container:
        config["container"] + "kraken2.sif"
    shell:
        """
        mkdir -p $(dirname {output.report}) 

        kraken2 \\
            --db {params.db} \\
            --paired \\
            --threads {resources.cpus_per_task} \\
            --memory-mapping \\
            --quick \\
            --use-names \\
            --report {output.report} \\
            --unclassified-out "{params.unclass_template}" \\
            --output - \\
            {input.r1} {input.r2} 2> {log} 
        """

# 3. Aggregation functions explicitly defined for R1 and R2
def get_r1_chunks(wildcards):
    checkpoint_output = checkpoints.split_fastq.get(prefix=wildcards.prefix).output.out_dir
    chunks = glob_wildcards(os.path.join(checkpoint_output, wildcards.prefix + "_R1_001_dedup.part_{chunk}.fastq")).chunk
    return expand(config["output"]["decont"] + "chunks/{prefix}/{chunk}_R_1_decont.fastq", prefix=wildcards.prefix, chunk=sorted(chunks))

def get_r2_chunks(wildcards):
    checkpoint_output = checkpoints.split_fastq.get(prefix=wildcards.prefix).output.out_dir
    chunks = glob_wildcards(os.path.join(checkpoint_output, wildcards.prefix + "_R1_001_dedup.part_{chunk}.fastq")).chunk
    return expand(config["output"]["decont"] + "chunks/{prefix}/{chunk}_R_2_decont.fastq", prefix=wildcards.prefix, chunk=sorted(chunks))

# 4. Final rule mapping directly to the functions
rule merge_decont_fastq:
    input:
        r1=get_r1_chunks,
        r2=get_r2_chunks
    output:
        r1=config["output"]["decont"] + "{prefix}_R1_001_dedup_decont.fastq",
        r2=config["output"]["decont"] + "{prefix}_R2_001_dedup_decont.fastq"
    shell:
        """
        cat {input.r1} > {output.r1}
        cat {input.r2} > {output.r2}
        """