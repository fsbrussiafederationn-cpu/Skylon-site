#!/usr/bin/env bash
# Тесты печатают строку «Failures: 0» и завершают Godot самостоятельно.
set -euo pipefail

usage() {
  echo "bash scripts/test.sh [--headless]"
  echo "Без флага нужны графический дисплей и OpenGL для двух тестов касаний."
}

if (( $# > 1 )); then usage >&2; exit 2; fi
case "${1:-}" in
  --headless) graphics=no ;;
  "") graphics=yes ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
godot_bin=${GODOT_BIN:-godot}
if ! command -v "$godot_bin" >/dev/null; then
  echo "Godot не найден. Укажи путь к исполняемому файлу через GODOT_BIN." >&2
  exit 2
fi
if [[ $graphics == yes && $(uname -s) == Linux && -z ${DISPLAY:-} && -z ${WAYLAND_DISPLAY:-} ]]; then
  echo "Для всех тестов запусти xvfb-run -a bash scripts/test.sh или открой графический сеанс." >&2
  echo "Без дисплея доступен режим --headless." >&2
  exit 2
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/fpv-tests.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
# Каждый процесс получает отдельное хранилище для user://acro.cfg.
run_godot() {
  local data="$work/$1"
  shift
  mkdir -p "$data"
  case ${OSTYPE:-} in
    darwin*) local -x HOME="$data" CFFIXED_USER_HOME="$data" ;;
    msys*|cygwin*) local -x APPDATA="$(cygpath -w "$data")" ;;
  esac
  XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$data/config" \
    "$godot_bin" --path "$root" --audio-driver Dummy "$@"
}

echo "Godot $("$godot_bin" --version)"
echo "Импорт ресурсов…"
if ! run_godot import --headless --import >"$work/import.log" 2>&1 || grep -q 'ERROR:' "$work/import.log"; then
  cat "$work/import.log" >&2
  exit 1
fi

suites=(
  session_test terrain_test flight_test campaign traffic endless osd_test layout_test horizon_test
  forest_start_test village_test scouts_test hiding_test fall_test blast_test
  scene_test damage_test camp_test player_test foot_round_test audio_test scenery_test workshop_test vampire_test
)
if [[ $graphics == yes ]]; then suites+=(touch_test foot_touch_test); fi

total=0
for suite in "${suites[@]}"; do
  args=(--headless)
  if [[ $suite == *touch_test ]]; then args=(--resolution 520x240); fi
  log="$work/$suite.log"
  printf '%-22s ' "$suite"
  # Ограничение кадров завершает зависший тест, если GDScript прервался до quit().
  if ! run_godot "$suite" "${args[@]}" --fixed-fps 60 --quit-after 20000 \
      --script "res://tests/$suite.gd" >"$log" 2>&1 \
      || grep -Eq 'ERROR:|^FAIL ' "$log" \
      || ! grep -Eq '^Failures: 0[[:space:]]*$' "$log"; then
    echo "Ошибка"
    cat "$log" >&2
    exit 1
  fi
  passed=$(grep -c '^PASS ' "$log")
  total=$((total + passed))
  echo "OK  $passed"
done
printf 'Все тесты прошли. Наборы — %d, проверки — %d.\n' "${#suites[@]}" "$total"
