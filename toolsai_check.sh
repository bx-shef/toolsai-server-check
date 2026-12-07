#!/usr/bin/env bash
# Tools AI — проверка сервера. Только читает, ничего не меняет; наружу — только GET без данных к указанным адресам.
# Запуск: bash toolsai_check.sh
# Флаги (складываются): --services-only — отдельная ВМ под сервисы; --vision — со зрением (картинки);
# --assistant-host — отдельный сервер помощника; --with-assistant — помощник на этой же ВМ;
# --assistant-url / --cowork-url / --portal-url — готовность сервисов и связь с порталом; --urls-only — без ресурсов.
# Пороги — из системных требований Tools AI: минимум, средний, с запасом.

VERSION="1.3.0"

# Уровни: ядра / память ГБ / диск ГБ свободно сверх Битрикса
MIN_CORES=8;  MIN_MEM=16; MIN_DISK=20
MID_CORES=12; MID_MEM=24; MID_DISK=30
FUL_CORES=16; FUL_MEM=32; FUL_DISK=50

# Режим --services-only: отдельная ВМ только под сервисы (Битрикс24 на другой ВМ).
# Уровни — расчёт по таблице требований; уровня «с запасом» нет.
SVC_MIN_CORES=6;  SVC_MIN_MEM=10; SVC_MIN_DISK=20
SVC_MID_CORES=10; SVC_MID_MEM=13; SVC_MID_DISK=30
MODE=all

# Флаг --vision: зрение — модель для картинок (bx-shef/toolsai-vision), по желанию.
# Добавка к каждому уровню: ядра на время разбора картинки / память ГБ (лимит контейнера) / диск ГБ под веса.
VIS_CORES=4; VIS_MEM=5; VIS_DISK=3
VISION=0

# Помощник (bx-shef/toolsai-assistant, каталог server/): веб-процесс и воркер на Go, Postgres, shef.cowork с Redis, Caddy.
# --assistant-host: сервер только под помощника. Норма — раздел «Что нужно» server/README.md помощника:
# от 2 CPU, 4 ГБ памяти, 20 ГБ диска, Docker Compose 2.24+. Своих моделей там нет — AVX2 не нужен.
AST_HOST_CORES=2; AST_HOST_MEM=4; AST_HOST_DISK=20
# --with-assistant: помощник на этой же ВМ. Добавка к каждому уровню:
# ядра — предел веб-процесса по умолчанию (ASSISTANT_CPUS=2);
# память — сумма пределов контейнеров по умолчанию (1 ГБ + 512 + 512 + 512 + 128 + 256 МБ ≈ 3 ГБ);
# диск — образы (~1 ГБ), журналы контейнеров (до 0,4 ГБ), база и файлы чата.
AST_CORES=2; AST_MEM=3; AST_DISK=5
WITH_AST=0
COMPOSE_MIN="2.24"
ASSISTANT_URL=""; COWORK_URL=""; PORTAL_URL=""; URLS_ONLY=0

# Переопределения нужны тестам (подставляют значения вместо чтения системы).
detect_cores() { [ -n "${TOOLSAI_CHECK_CORES:-}" ] && { echo "$TOOLSAI_CHECK_CORES"; return; }; nproc 2>/dev/null || echo 0; }
detect_mem_gb() {
  [ -n "${TOOLSAI_CHECK_MEM_GB:-}" ] && { echo "$TOOLSAI_CHECK_MEM_GB"; return; }
  local kb; kb=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null); kb=${kb:-0}
  echo $(( (kb + 524288) / 1048576 ))   # округление до ближайшего ГБ
}
detect_disk_gb() {
  [ -n "${TOOLSAI_CHECK_DISK_GB:-}" ] && { echo "$TOOLSAI_CHECK_DISK_GB"; return; }
  df -BG --output=avail / 2>/dev/null | tail -1 | tr -dc '0-9' | grep . || echo 0
}
detect_avx2() {
  [ -n "${TOOLSAI_CHECK_AVX2:-}" ] && { echo "$TOOLSAI_CHECK_AVX2"; return; }
  grep -c -m1 avx2 /proc/cpuinfo 2>/dev/null | head -1 || echo 0
}
detect_docker() {
  [ -n "${TOOLSAI_CHECK_DOCKER:-}" ] && { echo "$TOOLSAI_CHECK_DOCKER"; return; }
  command -v docker >/dev/null 2>&1 && echo 1 || echo 0
}
detect_compose() { # версия docker compose или пусто
  [ -n "${TOOLSAI_CHECK_COMPOSE+x}" ] && { echo "$TOOLSAI_CHECK_COMPOSE"; return; }
  command -v docker >/dev/null 2>&1 || return 0
  docker compose version --short 2>/dev/null | head -1 | sed 's/^v//; s/[-+].*//' | tr -dc '0-9.'
}
detect_virt() {
  [ -n "${TOOLSAI_CHECK_VIRT:-}" ] && { echo "$TOOLSAI_CHECK_VIRT"; return; }
  systemd-detect-virt 2>/dev/null || echo unknown
}
detect_ports() {
  [ -n "${TOOLSAI_CHECK_PORTS+x}" ] && { echo "$TOOLSAI_CHECK_PORTS"; return; }
  if command -v ss >/dev/null 2>&1; then
    ss -ltnH 2>/dev/null | awk '{n=split($4,a,":"); print a[n]}' | sort -nu | tr '\n' ' '
  fi
}

# Версия $1 не ниже $2 (числа через точку): код 0 — да.
ver_ge() {
  local IFS=. i a b; local -a x=($1) y=($2)
  for i in 0 1 2; do
    a=${x[i]:-0}; b=${y[i]:-0}; a=${a//[!0-9]/}; b=${b//[!0-9]/}; a=$((10#${a:-0})); b=$((10#${b:-0}))
    [ "$a" -gt "$b" ] && return 0; [ "$a" -lt "$b" ] && return 1
  done
  return 0
}

# Адрес сервиса: только http(s)://хост[:порт][/путь] — без логина, пароля и параметров, поэтому его можно печатать.
valid_url() { [[ $1 =~ ^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$ ]]; }

# Чем делать запрос: curl, wget или ничего. Тестам — TOOLSAI_CHECK_HTTP_CLI (только при TOOLSAI_CHECK_TEST=1).
http_cli() {
  if [ "${TOOLSAI_CHECK_TEST:-}" = 1 ] && [ -n "${TOOLSAI_CHECK_HTTP_CLI:-}" ]; then echo "$TOOLSAI_CHECK_HTTP_CLI"; return; fi
  if command -v curl >/dev/null 2>&1; then echo curl; elif command -v wget >/dev/null 2>&1; then echo wget; else echo none; fi
}

# GET без данных и без перехода по перенаправлениям, не дольше 15 с, читается не больше 9 КБ ответа.
# Печатает: первая строка — код HTTP (000 — нет соединения, nocli — нет ни curl, ни wget), дальше — заголовки
# и тело как есть. Ответ не выводится пользователю: из него берутся только код и отдельные поля.
# Тестам — TOOLSAI_CHECK_HTTP_STUB (только при TOOLSAI_CHECK_TEST=1): команда, которая получает адрес и печатает то же.
http_get() {
  if [ "${TOOLSAI_CHECK_TEST:-}" = 1 ] && [ -n "${TOOLSAI_CHECK_HTTP_STUB:-}" ]; then "$TOOLSAI_CHECK_HTTP_STUB" "$1"; return; fi
  local out code tmo=() mr=()
  command -v timeout >/dev/null 2>&1 && tmo=(timeout 15)
  case $(http_cli) in
    curl)  # -q: без ~/.curlrc; -i: код берётся из строки статуса, поэтому обрезка тела его не теряет
      out=$("${tmo[@]}" curl -q -s -i -m 10 --proto '=http,https' "$1" 2>/dev/null | head -c 9216) ;;
    wget)  # -S: заголовки в stderr — код виден и при 3xx/4xx/5xx; busybox не знает --max-redirect
      wget --help 2>&1 | grep -q -- --max-redirect && mr=(--max-redirect=0)
      out=$("${tmo[@]}" wget -S -q -T 10 -t 1 "${mr[@]}" -O - "$1" 2>&1 | head -c 9216) ;;
    *) printf 'nocli\n'; return ;;
  esac
  # последняя строка статуса: перед ответом сервера может быть ответ прокси
  code=$(grep -aoE '^ *HTTP/[0-9.]+ [0-9]{3}' <<<"$out" | tail -1 | awk '{print $2}')
  printf '%s\n%s\n' "${code:-000}" "$out"
}
# Поля JSON из ответа /health: только безопасные символы и не длиннее 64 (список — 512).
json_str() { grep -aoE "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" <<<"$2" | head -1 | sed 's/^[^:]*:[[:space:]]*"//; s/"$//' | tr -cd 'A-Za-z0-9._-' | head -c 64; }
json_list() { grep -aoE "\"$1\"[[:space:]]*:[[:space:]]*\[[^]]*\]" <<<"$2" | head -1 | cut -d'[' -f2 | tr -cd 'A-Za-z0-9._,-' | head -c 512; }
json_true() { grep -aqE "\"$1\"[[:space:]]*:[[:space:]]*true" <<<"$2"; }

# Уровень по ресурсам: min / mid / full / none
level_of() { # cores mem disk
  local c=$1 m=$2 d=$3
  if [ "$c" -ge $FUL_CORES ] && [ "$m" -ge $FUL_MEM ] && [ "$d" -ge $FUL_DISK ]; then echo full
  elif [ "$c" -ge $MID_CORES ] && [ "$m" -ge $MID_MEM ] && [ "$d" -ge $MID_DISK ]; then echo mid
  elif [ "$c" -ge $MIN_CORES ] && [ "$m" -ge $MIN_MEM ] && [ "$d" -ge $MIN_DISK ]; then echo min
  else echo none; fi
}
level_name() { case $1 in min) echo "минимум";; mid) echo "средний";; full) echo "с запасом";; *) echo "ниже минимума";; esac; }

levels_text() { # cores|mem|disk — пороги текущего режима
  local k=$1 a b c
  case $k in cores) a=$MIN_CORES; b=$MID_CORES; c=$FUL_CORES;; mem) a=$MIN_MEM; b=$MID_MEM; c=$FUL_MEM;; disk) a="+$MIN_DISK"; b="+$MID_DISK"; c="+$FUL_DISK";; esac
  case $MODE in ast) echo "$a";; svc) echo "$a / $b";; *) echo "$a / $b / $c";; esac
}

# Строка проверки: статус, что проверено, найдено, норма; при проблеме — что сделать.
# Статусы: ✓ в порядке, ⚠ стоит проверить, ✗ не хватает.
check_line() { # ok|warn|fail "что проверено" "найдено" "норма" "что сделать"
  local sign
  case $1 in ok) sign="✓";; warn) sign="⚠";; *) sign="✗";; esac
  printf '  %s %s: %s (норма %s)\n' "$sign" "$2" "$3" "$4"
  [ "$1" != ok ] && [ -n "${5:-}" ] && printf '      → %s\n' "$5"
}

usage() {
  echo 'Запуск: bash toolsai_check.sh [--services-only | --assistant-host] [--vision] [--with-assistant]'
  echo '        [--assistant-url=URL] [--cowork-url=URL] [--portal-url=URL] [--urls-only] [--strict]'
  echo 'Через stdin: bash -s -- [флаги] < toolsai_check.sh'
  echo '  --services-only    ВМ только под сервисы (Битрикс24 на другой ВМ)'
  echo '  --assistant-host   сервер только под помощника (портал облачный или на другой ВМ)'
  echo '  --vision           со зрением (картинки): добавка к нормам'
  echo '  --with-assistant   помощник на этой же ВМ: добавка к нормам'
  echo '  --assistant-url    адрес помощника, например https://assistant.example.by — GET /health'
  echo '  --cowork-url       адрес shef.cowork, например https://assistant.example.by/mcp-ai — GET /health'
  echo '  --portal-url       адрес портала — есть ли связь с этой машины'
  echo '  --urls-only        только адреса, без ресурсов этой машины'
  echo '  --strict           код 1, если сервер или сервис не готов; ошибка в флагах — код 2'
}

main() {
  local arg val strict=0
  for arg in "$@"; do
    case $arg in
      --services-only) [ "$MODE" = ast ] && MODE=both || MODE=svc ;;
      --assistant-host) [ "$MODE" = svc ] && MODE=both || MODE=ast ;;
      --vision) VISION=1 ;;
      --with-assistant) WITH_AST=1 ;;
      --urls-only) URLS_ONLY=1 ;;
      --strict) strict=1 ;;
      --assistant-url=*|--cowork-url=*|--portal-url=*)
        val=${arg#*=}; val=${val%/}
        if ! valid_url "$val"; then
          printf 'Адрес в %s: нужен http(s)://хост[:порт][/путь] без логина, пароля и параметров.\n' "${arg%%=*}" >&2; return 2
        fi
        case $arg in --assistant-url=*) ASSISTANT_URL=$val;; --cowork-url=*) COWORK_URL=$val;; *) PORTAL_URL=$val;; esac ;;
      -h|--help) usage; return 0 ;;
      *) printf 'Неизвестный флаг: %s. Справка: --help.\n' "${arg%%=*}" >&2; return 2 ;;
    esac
  done
  if [ "$MODE" = both ]; then
    echo '--services-only и --assistant-host не складываются: помощник на ВМ сервисов — --services-only --with-assistant.' >&2; return 2
  fi
  if [ "$URLS_ONLY" = 1 ] && [ -z "$ASSISTANT_URL$COWORK_URL$PORTAL_URL" ]; then
    echo '--urls-only без адресов: укажите --assistant-url, --cowork-url или --portal-url.' >&2; return 2
  fi
  if [ "$MODE" = ast ] && { [ "$WITH_AST" = 1 ] || [ "$VISION" = 1 ]; }; then
    echo '--assistant-host не складывается с --with-assistant и --vision: зрение ставят на ВМ сервисов.' >&2; return 2
  fi
  if [ "$MODE" = svc ]; then
    MIN_CORES=$SVC_MIN_CORES; MIN_MEM=$SVC_MIN_MEM; MIN_DISK=$SVC_MIN_DISK
    MID_CORES=$SVC_MID_CORES; MID_MEM=$SVC_MID_MEM; MID_DISK=$SVC_MID_DISK
    FUL_CORES=999; FUL_MEM=9999; FUL_DISK=9999
  elif [ "$MODE" = ast ]; then
    MIN_CORES=$AST_HOST_CORES; MIN_MEM=$AST_HOST_MEM; MIN_DISK=$AST_HOST_DISK
    MID_CORES=999; MID_MEM=9999; MID_DISK=9999
    FUL_CORES=999; FUL_MEM=9999; FUL_DISK=9999
  fi
  if [ "$VISION" = 1 ]; then
    MIN_CORES=$((MIN_CORES + VIS_CORES)); MIN_MEM=$((MIN_MEM + VIS_MEM)); MIN_DISK=$((MIN_DISK + VIS_DISK))
    MID_CORES=$((MID_CORES + VIS_CORES)); MID_MEM=$((MID_MEM + VIS_MEM)); MID_DISK=$((MID_DISK + VIS_DISK))
    FUL_CORES=$((FUL_CORES + VIS_CORES)); FUL_MEM=$((FUL_MEM + VIS_MEM)); FUL_DISK=$((FUL_DISK + VIS_DISK))
  fi
  if [ "$WITH_AST" = 1 ]; then
    MIN_CORES=$((MIN_CORES + AST_CORES)); MIN_MEM=$((MIN_MEM + AST_MEM)); MIN_DISK=$((MIN_DISK + AST_DISK))
    MID_CORES=$((MID_CORES + AST_CORES)); MID_MEM=$((MID_MEM + AST_MEM)); MID_DISK=$((MID_DISK + AST_DISK))
    FUL_CORES=$((FUL_CORES + AST_CORES)); FUL_MEM=$((FUL_MEM + AST_MEM)); FUL_DISK=$((FUL_DISK + AST_DISK))
  fi

  local todo=() warns=() svc_todo=() svc_warns=()
  echo "Tools AI — проверка сервера (toolsai_check.sh $VERSION). Скрипт только читает, ничего не меняет и не отправляет."
  echo
  if [ "$URLS_ONLY" = 1 ]; then
    echo "Режим: только адреса сервисов, ресурсы этой машины не проверяются."
    echo "Знаки: ✓ в порядке, ⚠ стоит проверить, ✗ нужно исправить."
  else
    check_resources
  fi
  check_urls

  echo
  echo "=== Сводка ==="
  # Отдельный итог для сервера и для сервисов: готовность одного не скрывает сбой другого.
  [ "$URLS_ONLY" = 1 ] || summary_part "Итог" "готово — сервер подходит для Tools AI" "не готов к Tools AI" "${todo[@]}"
  [ -z "$ASSISTANT_URL$COWORK_URL$PORTAL_URL" ] || summary_part "Итог по сервисам" "готово — сервисы отвечают" "сервисы не готовы" "${svc_todo[@]}"
  if [ $(( ${#warns[@]} + ${#svc_warns[@]} )) -gt 0 ]; then
    echo "Проверьте:"
    local w; for w in "${warns[@]}" "${svc_warns[@]}"; do echo "  ⚠ $w"; done
  fi
  if [ "$strict" = 1 ] && [ $(( ${#todo[@]} + ${#svc_todo[@]} )) -gt 0 ]; then return 1; fi
  return 0
}

summary_part() { # заголовок «готово» «не готов» пункты...
  local head=$1 good=$2 bad=$3; shift 3
  if [ $# -eq 0 ]; then echo "$head: $good."
  else echo "$head: $bad. Исправьте:"; local t; for t in "$@"; do echo "  ✗ $t"; done; fi
}

# Ресурсы и окружение этой машины. Дополняет todo и warns из main.
check_resources() {
  local cores mem disk avx2 docker virt ports lvl compose
  cores=$(detect_cores); mem=$(detect_mem_gb); disk=$(detect_disk_gb)
  avx2=$(detect_avx2); docker=$(detect_docker); virt=$(detect_virt); ports=$(detect_ports)
  [ "$avx2" -gt 0 ] 2>/dev/null && avx2=1 || avx2=0

  case $MODE in
    svc) echo "Режим: отдельная ВМ только под сервисы (Битрикс24 на другой ВМ)." ;;
    ast) echo "Режим: сервер только под помощника (портал облачный или на другой ВМ)." ;;
    *) echo "Режим: Битрикс24 и сервисы на одной ВМ." ;;
  esac
  [ "$VISION" = 1 ] && echo "Со зрением (картинки): к нормам добавлено $VIS_CORES ядра, $VIS_MEM ГБ памяти и $VIS_DISK ГБ диска."
  [ "$WITH_AST" = 1 ] && echo "С помощником на этой ВМ: к нормам добавлено $AST_CORES ядра, $AST_MEM ГБ памяти и $AST_DISK ГБ диска."
  echo "Знаки: ✓ в порядке, ⚠ стоит проверить, ✗ нужно исправить."
  echo
  case $MODE in
    ast) echo "Ресурсы (норма: минимум):" ;;
    svc) echo "Ресурсы (норма: минимум / средний):" ;;
    *) echo "Ресурсы (норма: минимум / средний / запас):" ;;
  esac
  if [ "$cores" -ge $MIN_CORES ]; then
    check_line ok "Ядра процессора" "$cores" "$(levels_text cores)"
  else
    check_line fail "Ядра процессора" "$cores" "от $MIN_CORES" "добавьте ядра виртуальной машине или возьмите сервер мощнее"
    todo+=("ядра: есть $cores, нужно от $MIN_CORES")
  fi
  if [ "$mem" -ge $MIN_MEM ]; then
    check_line ok "Память" "$mem ГБ" "$(levels_text mem)"
  else
    check_line fail "Память" "$mem ГБ" "от $MIN_MEM ГБ" "увеличьте память виртуальной машины"
    todo+=("память: есть $mem ГБ, нужно от $MIN_MEM ГБ")
  fi
  if [ "$disk" -ge $MIN_DISK ]; then
    if [ "$MODE" = ast ]; then
      check_line ok "Свободный диск" "$disk ГБ" "$MIN_DISK ГБ"
    else
      check_line ok "Свободный диск" "$disk ГБ" "$(levels_text disk) ГБ сверх Битрикса"
    fi
  else
    check_line fail "Свободный диск" "$disk ГБ" "от $( [ "$MODE" = ast ] || echo +)$MIN_DISK ГБ$( [ "$MODE" = ast ] || echo ' сверх Битрикса')" "освободите место или расширьте диск"
    todo+=("диск: свободно $disk ГБ, нужно от $MIN_DISK ГБ")
  fi
  if [ "$MODE" = ast ]; then
    echo "  ℹ Процессор, AVX2: $( [ "$avx2" = 1 ] && echo есть || echo нет ) — помощнику не нужен: своих моделей на этом сервере нет."
  elif [ "$avx2" = 1 ]; then
    check_line ok "Процессор, AVX2" "есть" "нужна поддержка AVX2"
  else
    check_line fail "Процессор, AVX2" "нет — модели не запустятся" "нужна поддержка AVX2" "включите передачу возможностей процессора виртуальной машине (тип CPU host) или смените хост"
    todo+=("процессор без AVX2: смените тип процессора ВМ или хост")
  fi

  echo
  echo "Окружение:"
  if [ "$docker" = 1 ]; then
    check_line ok "Docker" "установлен" "должен быть для своих сервисов"
  elif [ "$MODE" = ast ] || [ "$WITH_AST" = 1 ]; then
    check_line fail "Docker" "не найден" "нужен помощнику" "установите Docker Engine и плагин compose"
    todo+=("Docker не установлен: помощник работает в контейнерах")
  else
    check_line warn "Docker" "не найден" "нужен для своих сервисов" "установите Docker (если свои сервисы не нужны — можно пропустить)"
    warns+=("Docker не установлен: нужен, если запускаете свои сервисы")
  fi
  if [ "$docker" = 1 ] && { [ "$MODE" = ast ] || [ "$WITH_AST" = 1 ]; }; then
    compose=$(detect_compose)
    if [ -z "$compose" ]; then
      check_line fail "Docker Compose" "не найден" "$COMPOSE_MIN или новее" "установите плагин docker compose"
      todo+=("нет docker compose: нужен $COMPOSE_MIN или новее")
    elif ver_ge "$compose" "$COMPOSE_MIN"; then
      check_line ok "Docker Compose" "$compose" "$COMPOSE_MIN или новее"
    else
      check_line fail "Docker Compose" "$compose" "$COMPOSE_MIN или новее" "обновите плагин docker compose: старый оставляет порт сервера помощника открытым"
      todo+=("docker compose $compose: нужен $COMPOSE_MIN или новее")
    fi
  fi
  case $virt in
    lxc) check_line warn "Виртуализация" "lxc" "в LXC нужны nesting=1 и keyctl=1" "включите nesting=1 и keyctl=1 в настройках контейнера на хосте"
         warns+=("lxc: включите nesting=1 и keyctl=1 на хосте");;
    kvm|none) check_line ok "Виртуализация" "$virt" "kvm, none или другая полная";;
    *) check_line warn "Виртуализация" "$virt" "определить тип не удалось" "если это LXC — нужны nesting=1 и keyctl=1 на хосте"
       warns+=("тип виртуализации не определён: если это LXC — нужны nesting=1 и keyctl=1");;
  esac
  [ -n "$ports" ] && echo "  ℹ Занятые порты (TCP): $ports. Порты сервисов не должны пересекаться с ними."

  lvl=$(level_of "$cores" "$mem" "$disk"); [ "$avx2" = 1 ] || [ "$MODE" = ast ] || lvl=none
  echo
  echo "Уровень по ресурсам: $(level_name "$lvl")"
}


# Готовность сервисов и связь с порталом. Дополняет svc_todo и svc_warns из main.
# Адрес печатается целиком: valid_url пропускает только хост, порт и путь — секретов в нём нет.
check_urls() {
  [ -n "$ASSISTANT_URL$COWORK_URL$PORTAL_URL" ] || return 0
  local r code body ver commit miss why hint
  echo
  echo "Сервисы (GET без данных; ответ не печатается и не сохраняется):"
  if [ -n "$ASSISTANT_URL" ]; then
    r=$(http_get "$ASSISTANT_URL/health"); code=${r%%$'\n'*}; body=${r#*$'\n'}
    ver=$(json_str version "$body"); commit=$(json_str commit "$body")
    if [ "$code" = nocli ]; then
      check_line warn "Помощник $ASSISTANT_URL" "нет curl и wget" "ответ /health: 200 ok" "установите curl"; svc_warns+=("нет curl и wget: адреса не проверены")
    elif [ "$code" = 200 ] && { grep -aqxE 'ok\r?' <<<"$body" || json_true ready "$body"; }; then
      # Сейчас ответ — «ok»; JSON с ready/version/commit, как у shef.cowork, тоже принимается (toolsai-assistant#946).
      check_line ok "Помощник $ASSISTANT_URL" "/health: 200 ok — сервер и база отвечают${ver:+, версия $ver}${commit:+, коммит $commit}" "ответ /health: 200 ok"
      [ -n "$ver" ] || echo "  ℹ Версию помощник в /health не сообщает."
    else
      case $code in
        000) why="нет соединения"; hint="проверьте адрес, DNS, порт и что контейнеры помощника запущены (docker compose ps)" ;;
        200) why="ответ 200, но не «ok»"; hint="по адресу отвечает не помощник: проверьте адрес и порт" ;;
        503) why="ответ 503"; hint="база помощника недоступна: на сервере помощника docker compose ps и журнал postgres" ;;
        *) why="ответ $code"; hint="проверьте адрес и порт: /health помощника отвечает без входа и без перенаправлений" ;;
      esac
      check_line fail "Помощник $ASSISTANT_URL" "/health: $why" "ответ /health: 200 ok" "$hint"
      svc_todo+=("помощник $ASSISTANT_URL: /health — $why")
    fi
  fi
  if [ -n "$COWORK_URL" ]; then
    r=$(http_get "$COWORK_URL/health"); code=${r%%$'\n'*}; body=${r#*$'\n'}
    ver=$(json_str version "$body"); commit=$(json_str commit "$body")
    if [ "$code" = nocli ]; then
      check_line warn "shef.cowork $COWORK_URL" "нет curl и wget" "ready: true" "установите curl"; svc_warns+=("нет curl и wget: адреса не проверены")
    elif [ "$code" = 200 ] && json_true ready "$body"; then
      check_line ok "shef.cowork $COWORK_URL" "готов, версия ${ver:-?}, коммит ${commit:-?}" "ready: true"
      if grep -aqE '"missingScopes"[[:space:]]*:' <<<"$body"; then
        miss=$(json_list missingScopes "$body")
        if [ -z "$miss" ]; then
          check_line ok "Права приложения shef.cowork на портале" "все есть" "все права из карточки приложения"
        else
          check_line warn "Права приложения shef.cowork на портале" "не хватает: $miss" "все права из карточки приложения" "администратор портала добавляет права в карточке приложения shef.cowork и переустанавливает его"
          svc_warns+=("shef.cowork: порталу не хватает прав $miss")
        fi
      else
        echo "  ℹ Права приложения shef.cowork: сверки с порталом ещё не было."
      fi
    else
      case $code in
        000) why="нет соединения"; hint="проверьте адрес (с путём /mcp-ai, если shef.cowork на общем домене), DNS и порт" ;;
        200) why="ответ 200, но ready не true"; hint="по адресу отвечает не shef.cowork: проверьте путь /mcp-ai" ;;
        503) why="ответ 503"; hint="Redis shef.cowork не отвечает: docker compose ps и журнал redis" ;;
        *) why="ответ $code"; hint="проверьте адрес (с путём /mcp-ai, если shef.cowork на общем домене) и порт" ;;
      esac
      check_line fail "shef.cowork $COWORK_URL" "/health: $why${ver:+, версия $ver}" "ready: true" "$hint"
      svc_todo+=("shef.cowork $COWORK_URL: /health — $why")
    fi
  fi
  if [ -n "$PORTAL_URL" ]; then
    r=$(http_get "$PORTAL_URL"); code=${r%%$'\n'*}
    if [ "$code" = nocli ]; then
      check_line warn "Связь с порталом $PORTAL_URL" "нет curl и wget" "любой ответ HTTP" "установите curl"; svc_warns+=("нет curl и wget: адреса не проверены")
    elif [ "$code" != 000 ]; then
      check_line ok "Связь с порталом $PORTAL_URL" "ответ $code" "любой ответ HTTP"
    else
      check_line fail "Связь с порталом $PORTAL_URL" "нет соединения" "любой ответ HTTP" "откройте с этой машины исходящий HTTPS до портала: shef.cowork обращается к REST портала"
      svc_todo+=("нет связи с порталом $PORTAL_URL")
    fi
  fi
}

# При запуске через bash -s источник пуст. При source только определяем функции.
if [[ -z ${BASH_SOURCE[0]:-} || ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
