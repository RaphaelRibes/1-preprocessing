import csv
import glob
import urllib.request

output_fasta = "all_adapters.fasta"
csv_files = glob.glob("Sample_Index_seq*.csv")

# The raw URL for the Gist you provided
gist_url = "https://gist.githubusercontent.com/photocyte/3edd9401d0b13476e60f8b104c2575f8/raw/"

with open(output_fasta, 'w') as fasta_out:
    # 1. Parse and write custom indices from CSV files
    for file in csv_files:
        with open(file, 'r') as f_in:
            reader = csv.DictReader(f_in)
            for row in reader:
                sample = row['Sample'].strip()
                idx1 = row['index'].strip()
                idx2 = row['index2'].strip()

                fasta_out.write(f">{sample}_index1\n{idx1}\n")
                fasta_out.write(f">{sample}_index2\n{idx2}\n")

    # 2. Fetch and append the classic Illumina adapters from the Gist
    print("Downloading standard Illumina adapters from Gist...")
    try:
        with urllib.request.urlopen(gist_url) as response:
            illumina_fasta = response.read().decode('utf-8')
            fasta_out.write("\n")
            fasta_out.write(illumina_fasta)
        print("Successfully appended standard Illumina adapters.")
    except Exception as e:
        print(f"Failed to download from Gist: {e}")

print(f"Successfully created '{output_fasta}' for fastp.")