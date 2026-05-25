# High-Performance Computing Onboarding: HPL Benchmark Methodology & Analysis

## 1. Objective and Executive Summary
The goal of this project was to deploy, compile, and optimize the High-Performance Linpack (HPL) benchmark across four CPU-only nodes on the SoC Compute Cluster. The project was executed in five distinct partitions: hardware reconnaissance, software stack analysis, source compilation, baseline tuning, and multi-node scaling.

Through rigorous troubleshooting of cluster environment constraints (Slurm accounting, MPI launcher conflicts, asymmetric network device names, and intra-node shared memory deadlocks), a stable, automated 48-core execution pipeline was established. The final multi-node benchmark successfully completed with a valid residual verification.

## 2. Glossary of Core Concepts
* **HPC (High-Performance Computing):** Aggregating computing power to solve complex mathematical problems faster than standard computers.
* **HPL (High-Performance Linpack):** The industry-standard software used to benchmark supercomputers for the TOP500 list. It solves a dense system of linear equations ($Ax = b$).
* **GFLOPS (Giga Floating-Point Operations per Second):** The metric of speed. One GFLOP equals one billion mathematical operations per second.
* **MPI (Message Passing Interface):** The "Communicator." Software that allows CPU cores on entirely different physical motherboards to talk to each other over a network.
* **BLAS (Basic Linear Algebra Subprograms):** The "Math Engine." A low-level library that executes the actual math. The system's performance heavily depends on how well BLAS is optimized for the specific CPU.
* **Slurm:** The cluster's Workload Manager. It queues user requests and strictly allocates hardware resources to prevent jobs from crashing into each other.
* **Rpeak (Theoretical Peak):** The absolute maximum mathematical speed of the hardware, calculated as: $\text{Rpeak} = \text{Total Cores} \times \text{Clock Frequency} \times \text{FLOPs per cycle}$.

---

## Partition 1: Hardware Reconnaissance
**The Goal:** Mathematically derive the hardware constraints of the target CPU nodes (`xcn*`) to calculate the Theoretical Peak Performance (Rpeak).

**Step-by-Step:**
1. Established a secure tunnel to the internal network via the SoC VPN to bypass firewall timeouts on port 22.
2. Created a dedicated SoC UNIX ID and enabled Compute Cluster privileges via the web services portal to resolve Slurm `Invalid account` rejections.
3. Requested an interactive node session via `srun --partition=normal --pty bash -l`.
4. Executed `lscpu` to determine CPU architecture and core counts.
5. Executed `free -g` to map physical memory limits.

**Hardware Profile (Single `xcn` Node):**
* **Processors:** 2x Intel Xeon E5-2620 v3 (Haswell) @ 2.40 GHz.
* **Physical Cores:** 12 total (Hyperthreading ignored to prevent cache contention).
* **Instruction Set:** `avx2` / `fma` (16 FLOPs per clock cycle).
* **RAM:** 62 GB usable.

**Takeaway & Mathematical Target:**
The Rpeak for a single node is calculated as: $12 \text{ cores} \times 2.4 \text{ GHz} \times 16 \text{ FLOPs} = \mathbf{460.8 \text{ GFLOPS}}$.

---

## Partition 2: The Software Stack
**The Goal:** Locate the MPI communicator and BLAS math engine required to orchestrate and execute the benchmark.

**Step-by-Step:**
1. Attempted standard `module avail` commands, which failed. Sourced `/etc/profile` to initialize the environment.
2. Discovered the cluster does not use isolated modules for base compute; software is installed globally.
3. Executed `which mpicc` to locate the MPI compiler (`/usr/bin/mpicc`).
4. Executed `ldconfig -p | grep -i -E "mkl|blas"` to map installed math libraries.

**Obstacles Faced:**
* **GPU vs. CPU Libraries:** The system scan revealed highly optimized NVIDIA libraries (`libcublas.so`). Because the constraints strictly forbid GPU usage, these had to be avoided. 
* **Missing Intel MKL:** The cluster lacked an architecture-specific Intel Math Kernel Library (MKL). The only viable CPU option was the generic, unoptimized Reference BLAS (`/lib/x86_64-linux-gnu/libblas.so`).

**Takeaway:**
The lack of an optimized BLAS library established a severe performance bottleneck from the outset. Reference BLAS relies on generic arithmetic rather than leveraging the CPU's advanced vector instructions (`avx2`). 

---

## Partition 3: Compilation
**The Goal:** Compile the raw HPL source code (C/Fortran) directly on the target architecture to ensure hardware compatibility.

**Step-by-Step:**
1. Downloaded and extracted `hpl-2.3.tar.gz` via `wget`.
2. Duplicated a generic Linux configuration template (`Make.Linux_PII_CBLAS`) into `Make.soc_cluster`.
3. Edited the configuration file via `vim`:
   * Cleared legacy `MPdir` paths, allowing the global `mpicc` compiler to handle MPI mapping automatically.
   * Hardcoded the `LAdir` to point directly to the Reference BLAS location found in Partition 2.
   * Swapped the standard `gcc` compiler for the `mpicc` wrapper.
4. Executed `make arch=soc_cluster` to build the `xhpl` binary.

**Takeaway:**
Code must always be compiled natively on the execution hardware (Linux x86_64) rather than locally (e.g., on a local machine environment) to prevent immediate architectural incompatibility failures.

---

## Partition 4: Tuning and Single-Node Baseline
**The Goal:** Prove the engine works on a single core before scaling, and establish a baseline GFLOPS score.

**Step-by-Step:**
1. Configured `HPL.dat` for a tiny, single-core test:
   * **N (Problem Size):** 1000
   * **NB (Block Size):** 192 (Standard Intel sweet-spot for cache chunking)
   * **P x Q (Grid):** 1 x 1
2. Attempted to execute via `./xhpl` directly, which failed due to a lack of Slurm PMI support in the cluster's Open MPI build.
3. Executed the supervised launch: `mpirun -np 1 ./xhpl`.

**Obstacles Faced:**
* **The Legacy Parser:** Initial modifications to `HPL.dat` corrupted the file spacing, causing the vintage C parser to crash (`Value of NB less than 1`). This required replacing the file header with a strictly formatted template.
* **Slurm/MPI Conflicts:** The execution environment requires a strict hierarchy. Open MPI crashed when attempting to spawn multiple tasks without explicit Slurm `--ntasks` allocation, and crashed again when launched without the `mpirun` supervisor. 

**Takeaway:**
The baseline 1-core run achieved **~2.98 GFLOPS** (roughly 7.7% of the theoretical peak). This mathematically confirmed the theory from Partition 2: utilizing unoptimized Reference BLAS throttles the supercomputer's capability.

---

## Partition 5: Multi-Node Scaling and Network Optimization
**The Goal:** Maximize the cluster score utilizing the maximum allowed resources: 4 nodes (48 physical cores total) running under automated background batch execution.

**Step-by-Step:**
1. Configured `HPL.dat` for the scaled allocation:
   * **N (Problem Size):** 20000 (Optimized to balance numerical intensity and unoptimized engine runtime limits)
   * **NB (Block Size):** 192
   * **P x Q (Process Grid):** $6 \times 8 = 48$ tasks total.
2. Authored a batch file (`submit.sh`) to query 4 nodes and 12 tasks per node under Slurm execution.
3. Successfully isolated and resolved multiple cascading network bugs during runtime debugging.
4. Executed the final benchmark via `sbatch submit.sh` and verified the output matrix residuals.

**Advanced Network Obstacles Resolved:**
* **The Phantom Network Trap:** Open MPI automatically selected a dynamic management interface (`eno2` on the `192.168.56.0/21` subnet) instead of the cluster's primary data plane. This triggered firewall drop rules, hanging the allocation indefinitely.
* **Interface Name Asymmetry:** Attempting to force the physical device name (`eno0`) failed because interface naming strings varied across the allocated node boards (`xcnc[1-4]`). This was bypassed by configuring Open MPI to include resources strictly by IP subnet block: `--mca btl_tcp_if_include 192.168.48.0/21`.
* **Intra-Node Shared Memory Deadlock:** Cores residing on the same motherboard triggered file-size exhaustion crashes (`Read -1, expected 1228800, errno = 1`) when writing to Linux shared memory space (`vader`/`shm`). This required completely disabling shared-memory structures and forcing loopback network layers via `--mca btl tcp,self`.

**Final Scaling Results:**
```text
================================================================================
T/V                N    NB     P     Q               Time             Gflops
--------------------------------------------------------------------------------
WR00C2L4       20000   192     6     8             239.55         2.2267e+01

--------------------------------------------------------------------------------
||Ax-b||_oo/(eps*(||A||_oo*||x||_oo+||b||_oo)*N)=   2.63486412e-03 ...... PASSED
================================================================================