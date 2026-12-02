#!/usr/bin/env bash
#
# function to run tsmp2 preprocessing

pre_run(){

echo "Start Pre-processing run"

####################
# CLM
####################
if [[ "${modelid}" == *clm* ]]; then

echo "Start processing clm"

module use $OTHERSTAGES
module load Stages/2022  NVHPC/22.9  ParaStationMPI/5.5.0-1 CDO/2.0.2 NCO


# list contain dates needed for forcing
for yyyymm in "${listfrcfile[@]}"; do
   year="${yyyymm%%-*}"
   month="${yyyymm#*-}"
   mkdir -p $yyyymm # temporary directory for scripts

   # extract data from ERA5 meteocloud
   run_serial_step ${lsmforcgensrc_dir}/extract_ERA5_meteocloud.sh iyear=$year imonth=$month \
        outdir=${pre_dir}/${yyyymm} \
        || { echo "ERROR: extract_ERA5_meteocloud.sh failed for ${yyyymm}"; exit 1; } #quiet=y

#  # needs to be done in advance
#   # download from CDSAPI needs
#   python ${lsmforcgensrc_dir}/download_ERA5_input.py $year $month ${pre_dir}/${yyyymm}

   # link cdsapi data for preparation script
   ln -s ${cdsapi_dtadir}/download_era5_${year}_$month.zip ${yyyymm}/

   # preparation script
   run_serial_step ${lsmforcgensrc_dir}/prepare_ERA5_input.sh pathdata=${pre_dir}/${yyyymm} \
	                  iyear=$year imonth=$month wrkdir=${yyyymm} \
	                  || { echo "ERROR: prepare_ERA5_input.sh failed for ${yyyymm}"; exit 1; }

done
unset yyyymm year month

fi #eclm

if [[ "${modelid}" == *pdaf* ]]; then
if [[ "${modelid}" == *clm* ]]; then

cd "${lsmforcpertsrc_dir}"

# load environment
source ${pre_config_pdaf_env}
source ${pyvenv_pre_config_pdaf}/bin/activate

# list contain dates needed for forcing
for yyyymm in "${listfrcfile[@]}"; do
   year="${yyyymm%%-*}"
   month="${yyyymm#*-}"

   (
      exec srun --exclusive -n 1 python perturb_forcings.py \
       --years "${year}" \
       --months "${month}" \
       --num-ensemble ${num_ensemble} \
       --fdir ${eclmfrc_dir} \
       --outdir ${pdaffrc_dir}
   ) &

   # cap concurrent jobs at npnode (cores/tasks per node)
   while (( $(jobs -rp | wc -l) >= npnode )); do
      wait -n
   done

done
wait
unset yyyymm year month
deactivate


fi #eclm 
fi #pdaf

} # pre_run

