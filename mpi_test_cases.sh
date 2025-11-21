#!/bin/bash
#SBATCH --job-name=mpi_test_cases
#SBATCH --nodes=2
#SBATCH --ntasks=32
#SBATCH --ntasks-per-node=16
#SBATCH --cpus-per-task=1
#SBATCH --time=07:55:00
#SBATCH --output=output_%j.log
#SBATCH --error=error_%j.log
#SBATCH --exclusive
#SBATCH --mail-type=ALL
#SBATCH -- mail-user=bruno.elkfury@edu.pucrs.br

WORKDIR="/home/$USER/parallel-mandelbrot-mpi"
cd "$WORKDIR" || { echo "Erro ao entrar em $WORKDIR"; exit 1; }

# Arquivo dedicado de resultados
RESULTS_FILE="results_${SLURM_JOB_ID}.txt"

echo "Job ID: $SLURM_JOB_ID" | tee "$RESULTS_FILE"
echo "Data/Hora início: $(date)" | tee -a "$RESULTS_FILE"
echo "Nós alocados: $SLURM_JOB_NUM_NODES" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

# Compilar
mpicc mandelbrot_mpi.c -o mandelbrot_mpi -lm
gcc mandelbrot_seq.c -o mandelbrot_seq -lm

echo "Execução serial" | tee -a "$RESULTS_FILE"
start=$(date +%s.%N)
./mandelbrot_seq
end=$(date +%s.%N)
serial_time=$(echo "$end - $start" | bc)
echo "Tempo serial: ${serial_time}s" | tee -a "$RESULTS_FILE"

CORES_FISICOS=16

run_mpi() {
    local np=$1
    local nodes=$2
    local label=$3

    echo "" | tee -a "$RESULTS_FILE"
    echo "[$label] np=$np, nós=$nodes" | tee -a "$RESULTS_FILE"

    start=$(date +%s.%N)

    if [ "$label" = "sem_HT" ]; then
        srun -N "$nodes" -n "$np" --ntasks-per-core=1 ./mandelbrot_mpi
    else
        srun -N "$nodes" -n "$np" --ntasks-per-core=2 --overcommit ./mandelbrot_mpi
    fi

    end=$(date +%s.%N)
    elapsed=$(echo "$end - $start" | bc)
    echo "Tempo: ${elapsed}s" | tee -a "$RESULTS_FILE"
}

echo "" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"
echo "Testes SEM Hyper-Threading" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

for ((np=2; np<=32; np+=2)); do
    if (( np <= CORES_FISICOS )); then
        run_mpi "$np" 1 "sem_HT"
    else
        run_mpi "$np" 2 "sem_HT"
    fi
done

echo "" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"
echo "Testes COM Hyper-Threading" | tee -a "$RESULTS_FILE"
echo "============================================" | tee -a "$RESULTS_FILE"

for ((np=2; np<=64; np+=2)); do
    if (( np <= 2*CORES_FISICOS )); then
        run_mpi "$np" 1 "com_HT"
    else
        run_mpi "$np" 2 "com_HT"
    fi
done

echo "" | tee -a "$RESULTS_FILE"
echo "Data/Hora fim: $(date)" | tee -a "$RESULTS_FILE"
echo "Resultados salvos em: $WORKDIR/$RESULTS_FILE" | tee -a "$RESULTS_FILE"
