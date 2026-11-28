#!/usr/bin/env bash

sim_run(){

LOADENVS=${tsmp2_env}
CASE_DIR=${sim_dir}


if [[ ! -f $LOADENVS || -z "$LOADENVS" ]]; then
  echo "ERROR: Loadenvs script '$LOADENVS' does not exist."
  exit 1
fi

cd $CASE_DIR
source $LOADENVS

if [[ "${modelid}" == *clm* ]]; then

# Set PIO log files
job_id=$(sched_job_id)
if [[ -z "$job_id" || "$job_id" == " " ]]; then
  LOGID=$(date +%Y-%m-%d_%H.%M.%S)
else
  LOGID=$job_id
fi
mkdir -p logs timing/checkpoints
LOGDIR=$(realpath logs)
comps=(atm cpl esp glc ice lnd ocn rof wav)
for comp in ${comps[*]}; do
  LOGFILE="$LOGID.comp_${comp}.log"
  sed -i "s#diro.*#diro = \"$LOGDIR\"#" ${comp}_modelio.nml
  sed -i "s#logfile.*#logfile = \"$LOGFILE\"#" ${comp}_modelio.nml
done

# eCLM init_interp opens finidat_interp_dest.nc for writing on all PIO tasks, the HDF5 file lock lets all but one fail
[[ "${clm_use_init_interp}" == "true" ]] && export HDF5_USE_FILE_LOCKING=FALSE

fi # eclm

if [[ "${modelid}" == *parflow* ]]; then

export PARFLOW_DIR=${tsmp2_install_dir}

# ParFlow config
#tclsh ascii2pfb_slopes.tcl
#tclsh ascii2pfb_SoilInd.tcl
tclsh coup_oas.tcl

fi # parflow

# Run model
TIME_START=$(date +%s)
echo ">>> ${modelid} started at $(date +%H:%M:%S)"
${mpmd_run_cmd} ${mpmd_mapping_file}
run_status=$?
TIME_END=$(date +%s)
echo ">>> ${modelid} finished at $(date +%H:%M:%S)"
echo ">>> ${modelid} runtime: $(date -u -d "0 $TIME_END sec - $TIME_START sec" +"%H:%M:%S")"

if [[ ${run_status} -ne 0 ]]; then
  echo "ERROR: ${modelid} run failed with exit status ${run_status}"
  exit ${run_status}
fi

} # sim_run
