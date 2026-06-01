#!/bin/bash
#SBATCH --partition=normal
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=24
#SBATCH --time=02:00:00
#SBATCH --job-name=alan_hpl_exodia
#SBATCH --output=HPL_final.out

# Thread Pinning & Cache-Line Alignment
export OMP_NUM_THREADS=24
export OMP_PROC_BIND=true
export OMP_PLACES=cores

# Execute the compiled binary
mpirun -np 1 ./bin/soc_cluster/xhpl
