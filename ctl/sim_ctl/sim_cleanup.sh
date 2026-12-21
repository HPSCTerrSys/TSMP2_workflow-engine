#!/usr/bin/env bash

sim_cleanup(){

echo "###"
echo "# Cleanup Simulation"
echo "###"

parse_config_file ${conf_file} "sim_clean_general"

job_id=${simjobid:-$(sched_job_id)}
job_name=${simjobname:-$(sched_job_name)}

cd ${sim_dir} || { echo "ERROR: run directory not found: ${sim_dir}"; exit 1; }

file_op_mode=${file_op_mode:-"copy"}

file_op() {
    if [ "$file_op_mode" = "move" ]; then
        mv -v "$@"
    else
        cp -v "$@"
    fi
}

file_link() {
    ln -fv "$@" 2>/dev/null || cp -v "$@"
}

save_joblog() {
    # move sim logs
    if [[ "${scheduler}" == "pbs" ]]; then
      mv ${log_dir}/${job_name}.{e,o}${job_id} $1/${job_name}_${job_id}.out
    else
      mv ${log_dir}/${job_name}_${job_id}.{err,out} $1/.
    fi
    # job info
    case "${scheduler}" in
      slurm) echo $(scontrol show job ${job_id}) > $1/job_info.log ;;
      pbs)   qstat -f ${job_id} > $1/job_info.log 2>&1 ;;
      local) echo "local job ${job_name} (id ${job_id}) ran on $(hostname) at $(date)" > $1/job_info.log ;;
      *)     echo $(scontrol show job ${job_id}) > $1/job_info.log ;;
    esac
}

# failed run: keep the run directory as <sim_dir>_failed_<jobid>, no output and no restart stored
run_status=${run_status:-0}
if [[ "${modelid}" == *icon* ]] && ! grep -qsE "OK|RESTART" ${sim_dir}/finish.status; then
  echo "ERROR: ICON did not finish cleanly, finish.status: $(cat ${sim_dir}/finish.status 2>/dev/null || echo missing)"
  [[ ${run_status} -eq 0 ]] && run_status=1
fi
if [[ ${run_status} -ne 0 ]]; then
  save_joblog ${sim_dir}
  mv ${sim_dir} ${sim_dir}_failed_${job_id}
  echo "ERROR: run directory kept as ${sim_dir}_failed_${job_id}"
  exit ${run_status}
fi

simout_dir=${out_dir}/${caseid}${modelid}_${dateymd}
simrst_dir=${rst_dir}/${caseid}${dateymd}

# create a new simulation output directory
if [ -e "${simout_dir}" ]; then
  mv ${simout_dir} ${simout_dir}_bku$(date '+%Y%m%d%H%M%S')
fi
mkdir -p "${simout_dir}"

echo "Moving model output to simout and storing restart files"

mkdir -p "${simout_dir}/log" "${simout_dir}/nml" "${simout_dir}/rst" "${simout_dir}/bin"

cp -v ${tsmp2_env} ${simout_dir}/bin/

if [[ "${MODEL_ID}" == *-* ]]; then
  file_op ${sim_dir}/namcouple ${simout_dir}/nml/
fi # MODEL_ID oasis

if [[ "${modelid}" == *icon* ]]; then
  # Namelist
  file_op ${sim_dir}/NAMELIST_icon ${simout_dir}/nml/
  file_op ${sim_dir}/icon_master.namelist ${simout_dir}/nml/
  file_op ${sim_dir}/NAMELIST_ICON_output_atm ${simout_dir}/nml/

  # Model output
  mkdir -p ${simout_dir}/out/icon
  file_op ${sim_dir}/ICON_out_* ${simout_dir}/out/icon

  # Model log
  file_op ${sim_dir}/nml.atmo.log ${simout_dir}/log/
  file_op ${sim_dir}/*.dat ${simout_dir}/log/
  file_op ${sim_dir}/finish.status ${simout_dir}/log/

  # Restart
  mkdir -p ${simout_dir}/rst/icon ${simrst_dir}/icon
  file_link ${sim_dir}/${expid}_restart_ATMO_*.nc  ${simrst_dir}/icon # save twice as simout is archived
  file_op ${sim_dir}/${expid}_restart_ATMO_*.nc  ${simout_dir}/rst/icon

  # copy binary
  file_op icon ${simout_dir}/bin/

fi # icon

if [[ "${modelid}" == *clm* ]]; then
  # Namelist
  file_op ${sim_dir}/*_in ${simout_dir}/nml/
  file_op ${sim_dir}/datm.* ${simout_dir}/nml/

  # Model output
  mkdir -p ${simout_dir}/out/eclm
  file_op ${sim_dir}/eCLM_*.clm2.h* ${simout_dir}/out/eclm

  # Model log
  file_op ${sim_dir}/logs/${job_id}.comp_*.log ${simout_dir}/log/
  file_op ${sim_dir}/timing/model_timing_stats ${simout_dir}/log/

  # Restart
  mkdir -p ${simout_dir}/rst/eclm ${simrst_dir}/eclm
  file_link ${sim_dir}/eCLM_*.clm2.r* ${simrst_dir}/eclm # save twice as simout is archived
  file_op ${sim_dir}/eCLM_*.clm2.r* ${simout_dir}/rst/eclm

  # Copy binary
  file_op eclm ${simout_dir}/bin/

fi # clm

if [[ "${modelid}" == *parflow* ]]; then

  pfloutfrq=$(awk '$2 == "TimingInfo.DumpInterval" {print $3}' ${sim_dir}/coup_oas.tcl)
  pfloutmfilt=$(awk '$2 == "NetCDF.NumStepsPerFile" {print $3}' ${sim_dir}/coup_oas.tcl)

  # Namelist
  file_op ${sim_dir}/coup_oas.tcl ${simout_dir}/nml/

  # Restart
  mkdir -p ${simout_dir}/rst/parflow ${simrst_dir}/parflow
  pflnout=$(echo "( ((${simlenhr}/${pfloutfrq}) + ${pfloutmfilt} -1) / ${pfloutmfilt})" | bc)
  pflnlast=$(printf "%05d" $(echo "1 + (${pflnout} -1) * ${pfloutmfilt}" | bc))
  # save twice as simout is archived
  file_link ${sim_dir}/${EXP_ID}.out.${pflnlast}.nc ${simrst_dir}/parflow/${EXP_ID}.out.$(date -u -d "${datep1}" +%Y%m%d%H%M%S).nc # 2nd copy

  # Model output
  mkdir -p ${simout_dir}/out/parflow
  file_op ${sim_dir}/*.out.?????.nc ${simout_dir}/out/parflow
  file_link ${simout_dir}/out/parflow/${EXP_ID}.out.${pflnlast}.nc ${simout_dir}/rst/parflow

  # Model log
  file_op ${sim_dir}/*out.kinsol.log ${simout_dir}/log/
  file_op ${sim_dir}/*out.log ${simout_dir}/log/
  file_op ${sim_dir}/*out.timing* ${simout_dir}/log/

  # Copy binary
  file_op parflow ${simout_dir}/bin/

fi # parflow

# provenance
if [ -d ${sim_dir}/wfe ]; then
  mkdir -p ${simout_dir}/wfe
  file_op ${sim_dir}/wfe/* ${simout_dir}/wfe/
fi

[[ -f ${sim_dir}/${mpmd_mapping_file} ]] && file_op ${sim_dir}/${mpmd_mapping_file} ${simout_dir}/log/

# sim logs and job info
save_joblog ${simout_dir}/log

# remove run directory
rm -rf ${sim_dir:?}

} # sim_cleanup
