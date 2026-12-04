#!/usr/bin/env bash
# Тесты toolsai_check.sh на заглушках: значения подставляются переменными окружения.
cd "$(dirname "$0")/.." || exit 1
fail=0
ARGS=""
run() { # name expected-substring env...
  local name=$1 want=$2; shift 2
  local out; out=$(env "$@" bash toolsai_check.sh $ARGS 2>&1)
  if grep -qF -- "$want" <<<"$out"; then echo "ok   $name"; else echo "FAIL $name: нет «$want»"; echo "$out"; fail=1; fi
}
base="TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS=80"
run "мало ресурсов"   "Итог: не готов" $base TOOLSAI_CHECK_CORES=4 TOOLSAI_CHECK_MEM_GB=8 TOOLSAI_CHECK_DISK_GB=10 TOOLSAI_CHECK_AVX2=1
run "уровень none"    "Уровень по ресурсам: ниже минимума" $base TOOLSAI_CHECK_CORES=4 TOOLSAI_CHECK_MEM_GB=8 TOOLSAI_CHECK_DISK_GB=10 TOOLSAI_CHECK_AVX2=1
run "минимум"         "Уровень по ресурсам: минимум" $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "средний"         "Уровень по ресурсам: средний" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=24 TOOLSAI_CHECK_DISK_GB=30 TOOLSAI_CHECK_AVX2=1
run "с запасом"       "Уровень по ресурсам: с запасом" $base TOOLSAI_CHECK_CORES=16 TOOLSAI_CHECK_MEM_GB=32 TOOLSAI_CHECK_DISK_GB=50 TOOLSAI_CHECK_AVX2=1
run "память режет"    "Уровень по ресурсам: минимум" $base TOOLSAI_CHECK_CORES=16 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=50 TOOLSAI_CHECK_AVX2=1
run "нет AVX2"        "нет — модели не запустятся" $base TOOLSAI_CHECK_CORES=16 TOOLSAI_CHECK_MEM_GB=32 TOOLSAI_CHECK_DISK_GB=50 TOOLSAI_CHECK_AVX2=0
run "нет AVX2 итог"   "Уровень по ресурсам: ниже минимума" $base TOOLSAI_CHECK_CORES=16 TOOLSAI_CHECK_MEM_GB=32 TOOLSAI_CHECK_DISK_GB=50 TOOLSAI_CHECK_AVX2=0
run "lxc"             "nesting=1" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=lxc TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "без docker"      "Docker: не найден" TOOLSAI_CHECK_DOCKER=0 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
# режим --services-only (отдельная ВМ под сервисы)
ARGS="--services-only"
run "svc: 6/10/20 минимум" "Ядра процессора: 6 (норма 6 / 10)" $base TOOLSAI_CHECK_CORES=6 TOOLSAI_CHECK_MEM_GB=10 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "svc: 10/13/30 средний" "Уровень по ресурсам: средний" $base TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=13 TOOLSAI_CHECK_DISK_GB=30 TOOLSAI_CHECK_AVX2=1
run "svc: уровня запаса нет" "Уровень по ресурсам: средний" $base TOOLSAI_CHECK_CORES=32 TOOLSAI_CHECK_MEM_GB=64 TOOLSAI_CHECK_DISK_GB=500 TOOLSAI_CHECK_AVX2=1
run "svc: 5 ядер мало" "Итог: не готов" $base TOOLSAI_CHECK_CORES=5 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=50 TOOLSAI_CHECK_AVX2=1
run "svc: 8/16 хватает (в режиме all — минимум)" "Итог: готово" $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=11 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "svc: заголовок" "только под сервисы" $base TOOLSAI_CHECK_CORES=6 TOOLSAI_CHECK_MEM_GB=10 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
# флаг --vision: зрение (картинки) — к каждому уровню +4 ядра, +5 ГБ памяти, +3 ГБ диска
ARGS="--vision"
run "vision: заголовок" "Со зрением (картинки)" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=21 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "vision: нормы ядер" "Ядра процессора: 12 (норма 12 / 16 / 20)" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=21 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "vision: 12/21/23 минимум" "Уровень по ресурсам: минимум" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=21 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "vision: 8 ядер мало" "✗ ядра: есть 8, нужно от 12" $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "vision: 20 ГБ мало" "✗ память: есть 20 ГБ, нужно от 21 ГБ" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=20 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "vision: 22 ГБ диска мало" "✗ диск: свободно 22 ГБ, нужно от 23 ГБ" $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=21 TOOLSAI_CHECK_DISK_GB=22 TOOLSAI_CHECK_AVX2=1
run "vision: с запасом" "Уровень по ресурсам: с запасом" $base TOOLSAI_CHECK_CORES=20 TOOLSAI_CHECK_MEM_GB=37 TOOLSAI_CHECK_DISK_GB=53 TOOLSAI_CHECK_AVX2=1
ARGS="--services-only --vision"
run "svc+vision: нормы" "Ядра процессора: 10 (норма 10 / 14)" $base TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=15 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "svc+vision: режим" "только под сервисы" $base TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=15 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
run "svc+vision: 14 ГБ мало" "✗ память: есть 14 ГБ, нужно от 15 ГБ" $base TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=14 TOOLSAI_CHECK_DISK_GB=23 TOOLSAI_CHECK_AVX2=1
ARGS=""
# без --vision строки о зрении нет
out=$(env $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1 bash toolsai_check.sh)
if grep -qF "Со зрением" <<<"$out"; then echo "FAIL строка о зрении без --vision"; fail=1; else echo "ok   без --vision нормы прежние"; fi
# код не содержит имён хоста/адресов
out=$(env $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1 bash toolsai_check.sh)
if grep -qE "TAI1|Пришлите|пришлите" <<<"$out"; then echo "FAIL просьба прислать результат"; fail=1; else echo "ok   нечего присылать"; fi
run "подсказка при нехватке" "→ добавьте ядра" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=4 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "сводка: что исправить" "✗ ядра: есть 4, нужно от 8" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=4 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
# При чтении из stdin Bash должен передать флаги в main, как при запуске файла.
fixture=($base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=24 TOOLSAI_CHECK_DISK_GB=30 TOOLSAI_CHECK_AVX2=1)
for args in "" "--services-only" "--vision" "--services-only --vision"; do
  if file_out=$(env "${fixture[@]}" bash toolsai_check.sh $args) &&
     stdin_out=$(env "${fixture[@]}" bash -s -- $args < toolsai_check.sh) &&
     [[ -n $file_out && $stdin_out == "$file_out" ]]; then
    echo "ok   stdin $args"
  else
    echo "FAIL stdin $args"
    fail=1
  fi
done

for entry in file stdin; do
  check_cli() {
    if [[ $entry == file ]]; then bash toolsai_check.sh "$@"; else bash -s -- "$@" < toolsai_check.sh; fi
  }
  if ! help_out=$(check_cli --help) || ! grep -qF -- '--strict' <<<"$help_out"; then echo "FAIL справка $entry"; fail=1; fi
  rc=0
  check_cli --visoin >/dev/null 2>&1 || rc=$?
  if [[ $rc != 2 ]]; then echo "FAIL неизвестный флаг $entry"; fail=1; fi
  rc=0
  TOOLSAI_CHECK_CORES=1 check_cli --strict >/dev/null || rc=$?
  if [[ $rc != 1 ]]; then echo "FAIL код неготовности $entry"; fail=1; fi
done
if ! env "${fixture[@]}" bash toolsai_check.sh --strict >/dev/null; then echo "FAIL код готовности"; fail=1; fi

if source_out=$(bash -uc 'source ./toolsai_check.sh && declare -F main >/dev/null') && [[ -z $source_out ]]; then
  echo "ok   source"
else
  echo "FAIL source"
  fail=1
fi

# Первый заголовок релиза в CHANGELOG должен совпадать с версиями обоих скриптов.
check_versions() {
  local release
  release=$(awk '/^##[[:blank:]]+[0-9]+[.][0-9]+[.][0-9]+[[:space:]]*$/ { sub(/\r$/, ""); print $2; exit }') || return 1
  if [[ -n $release && $release == "$1" && $release == "$2" ]]; then
    echo "ok   версия $release"
  else
    echo "FAIL версия: changelog=$release sh=$1 php=$2"
    return 1
  fi
}

shv=$(sed -n 's/^VERSION="\(.*\)"/\1/p' toolsai_check.sh)
phpv=$(sed -n "s/.*TOOLSAI_CHECK_VERSION = '\(.*\)';.*/\1/p" toolsai_check.php | tr -d '\r')
check_versions "$shv" "$phpv" < CHANGELOG.md || fail=1

releases=$'## 2.10.3\n\n## 2.9.0'
check_versions 2.10.3 2.10.3 <<< "$releases" || fail=1
check_versions 2.10.3 2.10.3 <<< $'## Не выпущено\n\n'"$releases" || fail=1
for versions in "2.9.0 2.10.3" "2.10.3 2.9.0" "2.9.0 2.9.0"; do
  if check_versions $versions <<< "$releases" > /dev/null; then
    echo "FAIL пропущено рассогласование версий: $versions"; fail=1
  fi
done
if check_versions "" "" <<< "## Не выпущено" > /dev/null; then
  echo "FAIL пустые версии приняты за релиз"; fail=1
fi
exit $fail
