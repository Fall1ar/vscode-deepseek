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
print(f"  САМЫЙ ДЁШЕВЫЙ: {name} (route: {tag})  ->  ${cost:.2f}/мес")
print()
print("  Как зафиксировать (одним из):")
print(f"    1) дешёвый маршрут, авто-фолбэк:   model = {model}:floor")
print(f"    2) жёсткий пин:                    provider.order = [\"{tag}\"], allow_fallbacks = false")
print(f"    3) мягкий пин:                     provider.order = [\"{tag}\"], allow_fallbacks = true")
print("    4) дефолт (цена × скорость, с фолбэками): model = " + model)
print()
print("  Помни: batch-модели имеют отдельный id (model:batch) и асинхронны —")
print("  для интерактивного кодинга их не использовать.")
PY
