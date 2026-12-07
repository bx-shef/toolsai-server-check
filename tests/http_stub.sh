#!/usr/bin/env bash
# Двойник HTTP для tests/test_sh.sh: печатает код и тело, как http_get в toolsai_check.sh.
# Ответы задают переменные: STUB_ASSISTANT, STUB_COWORK, STUB_PORTAL — «код|тело». Нет переменной — 000.
# Каждый адрес пишется в STUB_LOG (если задан): тест сверяет, куда скрипт ходил.
url=$1
[ -n "${STUB_LOG:-}" ] && printf '%s\n' "$url" >> "$STUB_LOG"
case $url in
  */mcp-ai/health|*cowork*/health) resp=${STUB_COWORK:-000|} ;;
  */health) resp=${STUB_ASSISTANT:-000|} ;;
  *) resp=${STUB_PORTAL:-000|} ;;
esac
printf '%s\n%s\n' "${resp%%|*}" "${resp#*|}"
