configfile: "config/config.yaml"
import os

BASE_LOG = config.get("log",{}).get("decont","outputs/logs/decont/").replace("decont/","")

(PREFIXES,) = glob_wildcards(config["output"]["rmadap"] + "{prefix}_R1_001_dedup_rmadap.fastq")

rule all:
    input:
        expand(config["output"]["decont"] + "{prefix}_R1_001_dedup_rmadap_decont.fastq",prefix=PREFIXES),
        expand(config["output"]["decont"] + "{prefix}_R2_001_dedup_rmadap_decont.fastq",prefix=PREFIXES)

# 1. Download each genome dynamically based on the config URLs
rule download_genomes:
    output:
        config["databases"]["genomes_dir"] + "{genome}.fna.gz"
    params:
        url=lambda wildcards: config["genomes"][wildcards.genome]
    log:
        BASE_LOG + "download_{genome}.log"
    shell:
        # Changed to bracket notation and used wget's native -o flag for logging
        """
        wget -c {params[url]} -O {output} -o {log}
        """

# 2. Generate adapters fasta
rule generate_adapters_fasta:
    input:
        csvs=expand("databases/adapters/{csv}", csv=["Sample_Index_seq1.csv", "Sample_Index_seq2.csv", "Sample_Index_seq3.csv"]),
        script="databases/adapters/make.py"
    output:
        "databases/adapters/all_adapters.fasta"
    shell:
        """
        cd databases/adapters
        python make.py
        """

# 3. Concatenate and build the Bowtie2 index
rule build_bowtie2_index:
    input:
        genomes=expand(config["databases"]["genomes_dir"] + "{genome}.fna.gz",genome=config["genomes"].keys()),
        adapters="databases/adapters/all_adapters.fasta"
    output:
        idx_dir=directory(config["databases"]["bowtie2_index_dir"])
    params:
        prefix=config["databases"]["bowtie2_prefix"]
    resources:
        cpus_per_task=8,
        mem_mb=32000
    log:
        BASE_LOG + "build_bowtie2_index.log"
    container:
        config["container"] + "bowtie2.sif"
    shell:
        """
        mkdir -p {output.idx_dir}

        # 1. Decompress safely to a temporary flat file
        zcat {input.genomes} > {output.idx_dir}/temp_combined.fna
        cat {input.adapters} >> {output.idx_dir}/temp_combined.fna

        # 2. Build the LARGE index from the flat file
        bowtie2-build --large-index --threads {resources.cpus_per_task} \
            {output.idx_dir}/temp_combined.fna \
            {output.idx_dir}/{params.prefix} > {log} 2>&1

        # 3. Nuke the temporary flat file immediately to save storage
        rm {output.idx_dir}/temp_combined.fna
        """

# 3. Decontaminate the reads
rule bowtie2_decont:
    input:
        r1=config["output"]["rmadap"] + "{prefix}_R1_001_dedup_rmadap.fastq",
        r2=config["output"]["rmadap"] + "{prefix}_R2_001_dedup_rmadap.fastq",
        idx_dir=config["databases"]["bowtie2_index_dir"]
    output:
        r1=config["output"]["decont"] + "{prefix}_R1_001_dedup_rmadap_decont.fastq",
        r2=config["output"]["decont"] + "{prefix}_R2_001_dedup_rmadap_decont.fastq",
        metrics=config["output"]["decont"] + "{prefix}_bowtie2_metrics.txt"
    params:
        prefix=config["databases"]["bowtie2_prefix"],
        un_conc_template=config["output"]["decont"] + "{prefix}_R%_001_dedup_rmadap_decont.fastq"
    resources:
        cpus_per_task=12,
        mem_mb=32000
    log:
        BASE_LOG + "decont/{prefix}_bowtie2.log"
    container:
        config["container"] + "bowtie2.sif"
    shell:
        """
        bowtie2 --mm \\
            -p {resources.cpus_per_task} \\
            --very-sensitive --score-min L,0,-0.2 \\
            -x {input.idx_dir}/{params[prefix]} \\
            -1 {input.r1} -2 {input.r2} \\
            --un-conc {params[un_conc_template]} \\
            --met-file {output.metrics} -t \\
            > /dev/null 2> {log}
        """