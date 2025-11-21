#!/bin/bash
#SBATCH --job-name=mpi_test_cases
#SBATCH --partition=LAD_geral
#SBATCH --nodes=2
#SBATCH --ntasks=32
#SBATCH --ntasks-per-node=16
#SBATCH --cpus-per-task=1
#SBATCH --time=08:00:00
#SBATCH --output=output_%j.log
#SBATCH --error=error_%j.log
##SBATCH --exclusive

WORKDIR="/home/fppd3207/parallel-mandelbrot-mpi"
cd "$WORKDIR" || exit 1

RESULTS_FILE="results_${SLURM_JOB_ID}.txt"

echo "Job ID: $SLURM_JOB_ID" | tee "$RESULTS_FILE"
echo "Start: $(date)" | tee -a "$RESULTS_FILE"
echo "Partition: $SLURM_JOB_PARTITION" | tee -a "$RESULTS_FILE"
echo "Allocated nodes: $SLURM_JOB_NUM_NODES" | tee -a "$RESULTS_FILE"
echo "Allocated tasks (physical): $SLURM_NTASKS" | tee -a "$RESULTS_FILE"
echo "Physical cores per node assumed: 16" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

mpicc mandelbrot_mpi.c -o mandelbrot_mpi -lm
gcc mandelbrot_seq.c -o mandelbrot_seq -lm

echo "Serial run" | tee -a "$RESULTS_FILE"
start=$(date +%s.%N)
./mandelbrot_seq
end=$(date +%s.%N)
echo "SERIAL time: $(echo "$end-$start" | bc)s" | tee -a "$RESULTS_FILE"

CORES_FISICOS=16

run_mpi() {
    local np=$1
    local nodes=$2
    local label=$3
    local note=$4

    echo "" | tee -a "$RESULTS_FILE"
    echo "[$label] np=$np nodes=$nodes | $note" | tee -a "$RESULTS_FILE"

    start=$(date +%s.%N)

    case "$label" in
      sem_HT)
        # 1 por núcleo físico, sem oversubscribe
        srun -N "$nodes" -n "$np" --ntasks-per-core=1 ./mandelbrot_mpi
        ;;
      com_HT)
        # 2 por núcleo físico (HT), permite overcommit
        srun -N "$nodes" -n "$np" --ntasks-per-core=2 --overcommit ./mandelbrot_mpi
        ;;
      over_noHT)
        # oversubscribe sem HT: declara 1 por core, mas deixa overcommit
        srun -N "$nodes" -n "$np" --ntasks-per-core=1 --overcommit ./mandelbrot_mpi
        ;;
    esac

    end=$(date +%s.%N)
    elapsed=$(echo "$end - $start" | bc)
    echo "TIME: ${elapsed}s" | tee -a "$RESULTS_FILE"
}

echo "" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"
echo "1) SEM Hyper-Threading (1 proc/núcleo físico)" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

for ((np=2; np<=32; np+=2)); do
    if (( np <= CORES_FISICOS )); then
        run_mpi "$np" 1 sem_HT "1 proc/core físico (sem oversubscribe)"
    else
        run_mpi "$np" 2 sem_HT "1 proc/core físico em 2 nós"
    fi
done

echo "" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"
echo "2) COM Hyper-Threading (2 proc/núcleo físico)" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

for ((np=2; np<=64; np+=2)); do
    if (( np <= 2*CORES_FISICOS )); then
        run_mpi "$np" 1 com_HT "2 proc/core (HT) em 1 nó"
    else
        run_mpi "$np" 2 com_HT "2 proc/core (HT) em 2 nós"
    fi
done

echo "" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"
echo "3) OVERSUBSCRIBE SEM HT (mais proc que núcleos físicos)" | tee -a "$RESULTS_FILE"
echo "   (time-sharing puro, NÃO paralelismo físico)" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

# Aqui faz sentido testar só onde passa do físico
for ((np=18; np<=64; np+=2)); do
    if (( np <= CORES_FISICOS )); then
        run_mpi "$np" 1 over_noHT "oversubscribe sem HT em 1 nó"
    elif (( np <= 2*CORES_FISICOS )); then
        run_mpi "$np" 2 over_noHT "oversubscribe sem HT em 2 nós (até 32 físicos)"
    else
        # acima de 32 físicos, continua 2 nós mas oversubscrevendo mais ainda
        run_mpi "$np" 2 over_noHT "oversubscribe pesado sem HT em 2 nós"
    fi
done

echo "" | tee -a "$RESULTS_FILE"
echo "End: $(date)" | tee -a "$RESULTS_FILE"
echo "Saved: $WORKDIR/$RESULTS_FILE" | tee -a "$RESULTS_FILE"
