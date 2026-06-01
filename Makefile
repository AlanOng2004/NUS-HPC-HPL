all:
	make arch=soc_cluster

run:
	sbatch --wait submit.sh
	cat HPL_final.out
