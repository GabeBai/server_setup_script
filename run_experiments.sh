#!/usr/bin/env bash
set -euo pipefail

# Kaggle credentials for libcsv's CORD-19 metadata.csv download.
# WARNING: hardcoded — anyone with access to this repo can read them.
# Rotate at https://www.kaggle.com/settings if this repo becomes public or
# the key is otherwise exposed.
export KAGGLE_USERNAME="${KAGGLE_USERNAME:-personalbai}"
export KAGGLE_KEY="${KAGGLE_KEY:-b4a436c9b9504353cfd0e7681beaeda7}"

WORK_DIR="${WORK_DIR:-${HOME}/repo}"

REPOS=(
  "git@github.com:davsec-lab/libcsv_perfassure_result.git"
  "git@github.com:davsec-lab/cjson_perfassure_result.git"
  "git@github.com:davsec-lab/libbmp_result.git"
)

mkdir -p "${WORK_DIR}"

run_one() {
  local repo_url="$1"
  local name dir script logfile
  name="$(basename "${repo_url}" .git)"
  dir="${WORK_DIR}/${name}"

  echo
  echo "==========================================="
  echo "==> $(date '+%F %T') ${name}"
  echo "==========================================="

  if [[ -d "${dir}/.git" ]]; then
    echo "==> Pulling latest in ${dir}..."
    git -C "${dir}" fetch --all --prune
    git -C "${dir}" pull --ff-only
  else
    echo "==> Cloning ${repo_url} -> ${dir}..."
    git clone "${repo_url}" "${dir}"
  fi

  script="${dir}/run_all_performance.sh"
  if [[ ! -f "${script}" ]]; then
    echo "ERROR: ${script} not found" >&2
    return 1
  fi
  chmod +x "${script}"

  logfile="${dir}/run_all_performance.$(date '+%Y%m%d-%H%M%S').log"
  echo "==> Running ${script} (log: ${logfile})..."
  (cd "${dir}" && CPU_PIN_MODE=single PIN_CORES=2 ./run_all_performance.sh) 2>&1 | tee "${logfile}"

  echo "==> $(date '+%F %T') ${name} done."
}

for repo_url in "${REPOS[@]}"; do
  run_one "${repo_url}"
done

echo
echo "==========================================="
echo "$(date '+%F %T') All experiments completed."
echo "==========================================="
