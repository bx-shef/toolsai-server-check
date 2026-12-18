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
run "svc: большие серверы без запаса" "Уровень по ресурсам: средний" $base TOOLSAI_CHECK_CORES=1024 TOOLSAI_CHECK_MEM_GB=10000 TOOLSAI_CHECK_DISK_GB=10000 TOOLSAI_CHECK_AVX2=1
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
# --assistant-host: сервер только под помощника — норма 2 / 4 / 20 (server/README.md помощника), AVX2 не нужен
ARGS="--assistant-host"
run "assistant: большие серверы без дополнительных уровней" "Уровень по ресурсам: минимум" $base TOOLSAI_CHECK_CORES=1024 TOOLSAI_CHECK_MEM_GB=10000 TOOLSAI_CHECK_DISK_GB=10000 TOOLSAI_CHECK_AVX2=0 TOOLSAI_CHECK_COMPOSE=2.24
ast="TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_COMPOSE=2.29.1"
run "ast: 2/4/20 готово" "Итог: готово" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=0
run "ast: заголовок" "сервер только под помощника" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=0
run "ast: AVX2 не нужен" "помощнику не нужен" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=0
run "ast: уровень минимум без AVX2" "Уровень по ресурсам: минимум" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=0
run "ast: 3 ГБ мало" "✗ память: есть 3 ГБ, нужно от 4 ГБ" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=3 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "ast: без Docker — не готов" "✗ Docker не установлен: помощник работает в контейнерах" TOOLSAI_CHECK_DOCKER=0 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "ast: старый compose" "✗ docker compose 2.20.2: нужен 2.24 или новее" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_COMPOSE=2.20.2 TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "ast: compose 2.100 новее 2.24" "✓ Docker Compose: 2.100.0" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_COMPOSE=2.100.0 TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "ast: нет compose" "✗ нет docker compose" TOOLSAI_CHECK_DOCKER=1 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_COMPOSE= TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
# --with-assistant: помощник на этой же ВМ — добавка 2 ядра / 3 ГБ / 5 ГБ к каждому уровню
ARGS="--with-assistant"
run "with-ast: нормы" "Ядра процессора: 10 (норма 10 / 14 / 18)" $ast TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=19 TOOLSAI_CHECK_DISK_GB=25 TOOLSAI_CHECK_AVX2=1
run "with-ast: 18 ГБ мало" "✗ память: есть 18 ГБ, нужно от 19 ГБ" $ast TOOLSAI_CHECK_CORES=10 TOOLSAI_CHECK_MEM_GB=18 TOOLSAI_CHECK_DISK_GB=25 TOOLSAI_CHECK_AVX2=1
ARGS="--services-only --with-assistant --vision"
run "svc+ast+vision: нормы" "Ядра процессора: 12 (норма 12 / 16)" $ast TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=18 TOOLSAI_CHECK_DISK_GB=28 TOOLSAI_CHECK_AVX2=1
ARGS=""
# --assistant-host не складывается с --vision и --with-assistant; --urls-only требует адрес; плохой адрес — код 2
for bad in "--assistant-host --vision" "--assistant-host --with-assistant" "--urls-only" "--services-only --assistant-host" "--assistant-host --services-only" \
           "--cowork-url=https://u:p@x.by" "--assistant-url=https://x.by/?token=1" "--portal-url=ftp://x.by" "--assistant-url="; do
  rc=0; bash toolsai_check.sh $bad >/dev/null 2>&1 || rc=$?
  if [[ $rc == 2 ]]; then echo "ok   код 2: $bad"; else echo "FAIL код $rc вместо 2: $bad"; fail=1; fi
done
# пароль из адреса не попадает в вывод даже при ошибке
out=$(bash toolsai_check.sh "--cowork-url=https://user:s3cr3t@x.by" 2>&1)
if grep -qF "s3cr3t" <<<"$out"; then echo "FAIL пароль из адреса в выводе"; fail=1; else echo "ok   пароль из адреса не печатается"; fi

# Сервисы на двойнике HTTP (tests/http_stub.sh). Это не прогон реального сервиса.
stub="TOOLSAI_CHECK_TEST=1 TOOLSAI_CHECK_HTTP_STUB=$PWD/tests/http_stub.sh"
H='{"status":"ok","ready":true,"version":"1.12.0","commit":"0429b5a","missingScopes":[]}'
U="--urls-only --assistant-url=https://a.example.by --cowork-url=https://a.example.by/mcp-ai/ --portal-url=https://p.example.by"
ARGS="$U"
run "urls: зелёный помощник" "✓ Помощник https://a.example.by: /health: 200 ok" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: зелёный cowork" "✓ shef.cowork https://a.example.by/mcp-ai: готов, версия 1.12.0, коммит 0429b5a" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: права все" "✓ Права приложения shef.cowork на портале: все есть" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: портал 302" "✓ Связь с порталом https://p.example.by: ответ 302" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: итог зелёный" "Итог по сервисам: готово — сервисы отвечают." $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: без ресурсов" "ресурсы этой машины не проверяются" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" "STUB_PORTAL=302|"
run "urls: красный помощник 503" "база помощника недоступна" $stub "STUB_ASSISTANT=503|база недоступна" "STUB_COWORK=200|$H" "STUB_PORTAL=200|"
run "urls: красный cowork 503" "✗ shef.cowork https://a.example.by/mcp-ai: /health — ответ 503" $stub "STUB_ASSISTANT=200|ok" 'STUB_COWORK=503|{"status":"error","ready":false,"version":"1.12.0","commit":"x"}' "STUB_PORTAL=200|"
run "urls: cowork без связи" "/health — нет соединения" $stub "STUB_ASSISTANT=200|ok" "STUB_PORTAL=200|"
run "urls: портал недоступен" "✗ нет связи с порталом https://p.example.by" $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H"
run "urls: не хватает прав" "порталу не хватает прав crm,im" $stub "STUB_ASSISTANT=200|ok" 'STUB_COWORK=200|{"ready":true,"version":"1.12.0","commit":"c","missingScopes":["crm","im"]}' "STUB_PORTAL=200|"
run "urls: сверки прав не было" "сверки с порталом ещё не было" $stub "STUB_ASSISTANT=200|ok" 'STUB_COWORK=200|{"ready":true,"version":"1.12.0","commit":"c"}' "STUB_PORTAL=200|"
run "urls: помощник JSON с версией" "сервер и база отвечают, версия 0.2.0, коммит abc1234" $stub 'STUB_ASSISTANT=200|{"status":"ok","ready":true,"version":"0.2.0","commit":"abc1234"}' "STUB_COWORK=200|$H" "STUB_PORTAL=200|"
run "urls: помощник JSON ready:false" "✗ помощник https://a.example.by: /health — ответ 200" $stub 'STUB_ASSISTANT=200|{"ready":false}' "STUB_COWORK=200|$H" "STUB_PORTAL=200|"
run "urls: 200 не ok — сбой" "✗ помощник https://a.example.by: /health — ответ 200" $stub "STUB_ASSISTANT=200|<html>" "STUB_COWORK=200|$H" "STUB_PORTAL=200|"
# поля из ответа очищаются: разметка и кавычки не проходят в вывод
run "urls: очистка версии" "версия 1.0scriptx" $stub "STUB_ASSISTANT=200|ok" 'STUB_COWORK=200|{"ready":true,"version":"1.0<script>x","commit":"c","missingScopes":[]}' "STUB_PORTAL=200|"
ARGS=""
# Отдельный итог: сервер готов, сервис упал — первый не скрывает второй; --strict даёт 1
out=$(env $base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=24 TOOLSAI_CHECK_DISK_GB=30 TOOLSAI_CHECK_AVX2=1 $stub "STUB_ASSISTANT=000|" \
  bash toolsai_check.sh --strict --assistant-url=https://a.example.by); rc=$?
if grep -qF "Итог: готово" <<<"$out" && grep -qF "Итог по сервисам: сервисы не готовы" <<<"$out" && [[ $rc == 1 ]]; then
  echo "ok   раздельный итог и --strict"; else echo "FAIL раздельный итог (rc=$rc)"; echo "$out"; fail=1; fi
# куда ходит скрипт: только /health сервисов и корень портала
log=$(mktemp); env $stub STUB_LOG="$log" "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|$H" bash toolsai_check.sh $U >/dev/null
if [[ $(tr '\n' ' ' < "$log") == "https://a.example.by/health https://a.example.by/mcp-ai/health https://p.example.by " ]]; then
  echo "ok   адреса запросов"; else echo "FAIL адреса запросов: $(tr '\n' ' ' < "$log")"; fail=1; fi
rm -f "$log"
# без адресов запросов нет и блока сервисов нет
out=$(env $base TOOLSAI_CHECK_CORES=8 TOOLSAI_CHECK_MEM_GB=16 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1 bash toolsai_check.sh)
if grep -qF "Сервисы" <<<"$out" || grep -qF "Итог по сервисам" <<<"$out"; then echo "FAIL блок сервисов без адресов"; fail=1; else echo "ok   без адресов — как раньше"; fi

# пробелы в JSON допустимы; длинное поле обрезается до 64 знаков
ARGS="--urls-only --cowork-url=https://a.example.by/mcp-ai"
run "urls: JSON с пробелами" "готов, версия 1.12.0" $stub "STUB_ASSISTANT=200|ok" 'STUB_COWORK=200|{"ready": true, "version": "1.12.0", "commit": "c", "missingScopes": []}' "STUB_PORTAL=200|"
ARGS=""
long=$(printf 'v%.0s' {1..300})
out=$(env $stub "STUB_ASSISTANT=200|ok" "STUB_COWORK=200|{\"ready\":true,\"version\":\"$long\"}" bash toolsai_check.sh --urls-only --cowork-url=https://a.example.by/mcp-ai)
if grep -qE "v{65}" <<<"$out"; then echo "FAIL длинная версия не обрезана"; fail=1; else echo "ok   длинная версия обрезана"; fi
# без TOOLSAI_CHECK_TEST двойник не подключается: переменной окружения нельзя подменить итог
tmpd=$(mktemp -d)
mk() { printf '#!/bin/sh\n%s\n' "$2" > "$tmpd/$1"; chmod +x "$tmpd/$1"; }
mk fake 'echo 200; echo ok'
out=$(env TOOLSAI_CHECK_HTTP_STUB="$tmpd/fake" bash toolsai_check.sh --urls-only --assistant-url=http://127.0.0.1:9)
if grep -qF "✓ Помощник" <<<"$out"; then echo "FAIL двойник без TOOLSAI_CHECK_TEST"; fail=1; else echo "ok   двойник только в режиме тестов"; fi

# http_get на поддельных curl и wget в PATH: код из строки статуса, большое тело, wget при 3xx/5xx
hg() { env PATH="$tmpd:$PATH" TOOLSAI_CHECK_TEST=1 "$@" bash -c 'source ./toolsai_check.sh; http_get http://x.example/health | head -1'; }
hgcheck() { # имя ожидаемый-код env...
  local name=$1 want=$2 got; shift 2; got=$(hg "$@")
  if [[ $got == "$want" ]]; then echo "ok   $name"; else echo "FAIL $name: $got вместо $want"; fail=1; fi
}
mk curl 'printf "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\r\nok"'
hgcheck "curl: код 200" 200 TOOLSAI_CHECK_HTTP_CLI=curl
mk curl 'printf "HTTP/1.1 200 Connection established\r\n\r\nHTTP/2 503 \r\n\r\nbaza"'
hgcheck "curl: код после ответа прокси" 503 TOOLSAI_CHECK_HTTP_CLI=curl
mk curl 'exit 7'
hgcheck "curl: нет соединения" 000 TOOLSAI_CHECK_HTTP_CLI=curl
mk curl 'printf "HTTP/1.1 200 OK\r\n\r\n"; head -c 200000 /dev/zero | tr "\000" a'
hgcheck "curl: большое тело" 200 TOOLSAI_CHECK_HTTP_CLI=curl
mk wget 'case "$*" in *--help*) echo "--max-redirect";; *) echo "  HTTP/1.1 302 Found" >&2; exit 8;; esac'
hgcheck "wget: 302 — код, а не «нет соединения»" 302 TOOLSAI_CHECK_HTTP_CLI=wget
mk wget 'case "$*" in *--help*) echo busybox;; *--max-redirect*) exit 1;; *) echo "  HTTP/1.1 503 Service Unavailable" >&2; exit 8;; esac'
hgcheck "wget без --max-redirect (busybox)" 503 TOOLSAI_CHECK_HTTP_CLI=wget
hgcheck "нет curl и wget" nocli TOOLSAI_CHECK_HTTP_CLI=none
rm -rf "$tmpd"
ARGS="--urls-only --assistant-url=https://a.example.by"
run "nocli: предупреждение" "⚠ Помощник https://a.example.by: нет curl и wget" TOOLSAI_CHECK_TEST=1 TOOLSAI_CHECK_HTTP_CLI=none
ARGS=""

# ver_ge: числа, а не строки
for c in "2.24:2.24:0" "2.24.0:2.24:0" "2.23.9:2.24:1" "2.3:2.24:1" "2.100.0:2.24:0" "3.0:2.24:0" ":2.24:1"; do
  IFS=: read -r a b want <<<"$c"
  rc=0; bash -c 'source ./toolsai_check.sh; ver_ge "$1" "$2"' _ "$a" "$b" || rc=$?
  if [[ $rc == "$want" ]]; then echo "ok   ver_ge «$a» ≥ $b: $want"; else echo "FAIL ver_ge «$a» $b: $rc"; fail=1; fi
done
# предрелизный суффикс compose срезается: 2.24-rc1 → 2.24, а не 2.241
out=$(PATH="$(mktemp -d):$PATH"; d=${PATH%%:*}; printf '#!/bin/sh\necho v2.9-rc1\n' > "$d/docker"; chmod +x "$d/docker"; bash -c 'source ./toolsai_check.sh; detect_compose')
if [[ $out == 2.9 ]]; then echo "ok   compose: суффикс срезан"; else echo "FAIL compose: «$out»"; fail=1; fi
# границы --assistant-host и --with-assistant без Docker
ARGS="--assistant-host"
run "ast: 1 ядро мало" "✗ ядра: есть 1, нужно от 2" $ast TOOLSAI_CHECK_CORES=1 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=20 TOOLSAI_CHECK_AVX2=1
run "ast: 19 ГБ диска мало" "✗ диск: свободно 19 ГБ, нужно от 20 ГБ" $ast TOOLSAI_CHECK_CORES=2 TOOLSAI_CHECK_MEM_GB=4 TOOLSAI_CHECK_DISK_GB=19 TOOLSAI_CHECK_AVX2=1
ARGS="--with-assistant"
run "with-ast: без Docker — не готов" "✗ Docker не установлен" TOOLSAI_CHECK_DOCKER=0 TOOLSAI_CHECK_VIRT=kvm TOOLSAI_CHECK_PORTS= TOOLSAI_CHECK_CORES=16 TOOLSAI_CHECK_MEM_GB=32 TOOLSAI_CHECK_DISK_GB=60 TOOLSAI_CHECK_AVX2=1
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
fixture=($base TOOLSAI_CHECK_CORES=12 TOOLSAI_CHECK_MEM_GB=24 TOOLSAI_CHECK_DISK_GB=30 TOOLSAI_CHECK_AVX2=1
  TOOLSAI_CHECK_COMPOSE=2.29.1 TOOLSAI_CHECK_TEST=1 "TOOLSAI_CHECK_HTTP_STUB=$PWD/tests/http_stub.sh" "STUB_ASSISTANT=200|ok" "STUB_PORTAL=200|")
for args in "" "--services-only" "--vision" "--services-only --vision" "--assistant-host" "--with-assistant --vision"             "--assistant-host --assistant-url=https://a.example.by --portal-url=https://p.example.by" "--urls-only --cowork-url=https://a.example.by/mcp-ai"; do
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
