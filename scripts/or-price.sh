#!/usr/bin/env bash
# Сколько стоит модель через OpenRouter: кто самый дешёвый прямо сейчас и как его зафиксировать.
# Ключ НЕ нужен — используются публичные эндпоинты.
#
#   ./or-price.sh
#   ./or-price.sh deepseek/deepseek-v4.1-flash-1017
#   ./or-price.sh deepseek/deepseek-v4.1-flash-1017 100 40 100000 0.95 3000000
#      сессии   ходы   контекст   доля_кэша   вывод_в_месяц
set -euo pipefail

MODEL="${1:-deepseek/deepseek-v4.1-flash-1017}"
SESSIONS="${2:-100}"
TURNS="${3:-40}"
CTX="${4:-100000}"
CACHE="${5:-0.95}"
OUT="${6:-3000000}"

echo "Модель:  $MODEL"
echo "Профиль: $SESSIONS сессий x $TURNS ходов x $CTX токенов, кэш $CACHE, вывод $OUT/мес"
echo

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

curl -s --max-time 30 "https://openrouter.ai/api/v1/models/${MODEL}/endpoints" -o "$tmp"

python3 - "$tmp" "$SESSIONS" "$TURNS" "$CTX" "$CACHE" "$OUT" "$MODEL" <<'PY'
import json, sys

path, sess, turns, ctx, cache, out, model = sys.argv[1:8]
sess, turns, ctx, cache, out = float(sess), float(turns), float(ctx), float(cache), float(out)

try:
    eps = json.load(open(path))['data']['endpoints']
except Exception as exc:
    print("  не удалось разобрать ответ:", exc)
    sys.exit(1)

total_in = sess * turns * ctx
fresh_m  = total_in * (1 - cache) / 1e6
cached_m = total_in * cache / 1e6
out_m    = out / 1e6

rows = []
for e in eps:
    p = e.get('pricing') or {}
    try:
        i = float(p['prompt']) * 1e6
        o = float(p['completion']) * 1e6
        c = float(p.get('input_cache_read') or 0) * 1e6
    except Exception:
        continue
    cost = fresh_m * i + cached_m * c + out_m * o
    rows.append((cost, e.get('provider_name'), (e.get('tag') or '').split('/')[0], i, o, c))

if not rows:
    print("  провайдеры не вернулись")
    sys.exit(1)

rows.sort()
print(f"  {'провайдер':<18}{'route':<20}{'in':>9}{'out':>9}{'cache':>10}{'$/мес':>8}")
print("  " + "-" * 74)
for cost, name, tag, i, o, c in rows[:8]:
    print(f"  {name:<18}{tag:<20}{i:>9.4f}{o:>9.4f}{c:>10.5f}{cost:>8.2f}")

cost, name, tag, i, o, c = rows[0]
print()
print(f"  САМЫЙ ДЁШЕВЫЙ ПО ИТОГУ: {name} (route: {tag})  ->  ${cost:.2f}/мес")
cheapest_out = min(rows, key=lambda r: r[4])
print(f"  САМЫЙ ДЁШЁВЫЙ ПО ВЫВОДУ: {cheapest_out[1]} ({cheapest_out[2]})  out=${cheapest_out[4]:.4f}/M  ->  ${cheapest_out[0]:.2f}/мес")
print()
print("  Как зафиксировать (одним из):")
print(f"    1) мягкий пин (рекомендуется):     provider.order = [\"{cheapest_out[2]}\"], allow_fallbacks = true")
print(f"    2) жёсткий пин:                   provider.order = [\"{cheapest_out[2]}\"], allow_fallbacks = false")
print("    3) через OpenRouter-пресет (работает в Cline/Codex/Claude Code/Aider):")
print(f"       создать пресет deepseek-cheap: model=deepseek/deepseek-v4.1-flash-1017,")
print(f"       provider={{\"order\":[\"{cheapest_out[2]}\"],\"allow_fallbacks\":true}}")
print("       и указать model = \"@preset/deepseek-cheap\"")
print()
print("  ВАЖНО: дефолтная маршрутизация и суффикс :floor сортируют провайдеров")
print("  ПО ЦЕНЕ ВВОДА, а не по итоговой стоимости. Для agentic-кодинга вывод")
print("  (reasoning-токены) стоит дороже ввода, поэтому дефолт может увести")
print("  на провайдера с дешёвым вводом и дорогим выводом — проверено: Wafer.")
print("  Плюс кэш локален для провайдера: смена провайдера между запросами")
print("  обнуляет кэш, и весь ввод идёт по полной цене.")
print()
print("  Batch-модели имеют отдельный id (model:batch) и асинхронны —")
print("  для интерактивного кодинга их не использовать.")
PY
