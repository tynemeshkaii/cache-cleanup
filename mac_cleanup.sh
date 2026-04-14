#!/bin/bash
# ============================================================
#  mac_cleanup.sh v4.0 — Глубокая, безопасная чистка macOS
#  Fixes: subshell TOTAL_MB, ложные ok(), сломанный ask()
#  New:   --dry-run, браузеры, Xcode, brew, npm/yarn/pnpm
# ============================================================

set -euo pipefail

# ── Флаги ────────────────────────────────────────────────────
DRY_RUN=0
AGGRESSIVE=0   # --aggressive: sudo log erase + purge (opt-in)

for arg in "$@"; do
    case "$arg" in
        --dry-run)    DRY_RUN=1 ;;
        --aggressive) AGGRESSIVE=1 ;;
        --help)
            echo "Использование: $0 [--dry-run] [--aggressive]"
            echo "  --dry-run     Показать что будет удалено, без удаления"
            echo "  --aggressive  Включить sudo log erase --all и purge"
            exit 0
            ;;
    esac
done

LOG_DIR="$HOME/Library/Logs"
LOG_FILE="$LOG_DIR/mac_cleanup_v4.log"

mkdir -p "$LOG_DIR"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

log()     { echo -e "$1" | tee -a "$LOG_FILE"; }
info()    { log "${CYAN}→${NC} $1"; }
ok()      { log "${GREEN}✓${NC} $1"; }
warn()    { log "${YELLOW}⚠${NC}  $1"; }
dry()     { log "  ↷ [dry-run] $1"; }
section() { log "\n${BOLD}${CYAN}── $1 ──${NC}"; }
hr()      { log "$(printf '═%.0s' {1..50})"; }

TOTAL_MB=0

dir_size_mb() {
    du -sk "$1" 2>/dev/null | awk '{print int($1/1024)}' || echo 0
}

# Удаляет путь целиком.
# FIX: использует if/else вместо || true, чтобы ok() не врал.
safe_rm() {
    local path="$1"
    [ -e "$path" ] || [ -d "$path" ] || return 0
    local mb
    mb=$(dir_size_mb "$path")
    if [ "$DRY_RUN" -eq 1 ]; then
        dry "Будет удалено: $path (~${mb} MB)"
        TOTAL_MB=$(( TOTAL_MB + mb ))
        return 0
    fi
    if rm -rf "$path" 2>/dev/null || sudo rm -rf "$path" 2>/dev/null; then
        ok "Удалено: $path (~${mb} MB)"
        TOTAL_MB=$(( TOTAL_MB + mb ))
    else
        warn "Не удалось удалить: $path"
    fi
}

# Очищает содержимое директории, оставляя саму папку.
# Безопаснее для системных каталогов типа ~/Library/Caches.
safe_clear() {
    local dir="$1"
    [ -d "$dir" ] || return 0
    local mb
    mb=$(dir_size_mb "$dir")
    if [ "$DRY_RUN" -eq 1 ]; then
        dry "Будет очищена: $dir (~${mb} MB)"
        TOTAL_MB=$(( TOTAL_MB + mb ))
        return 0
    fi
    local had_error=0
    while IFS= read -r -d '' item; do
        rm -rf "$item" 2>/dev/null || { warn "Нет доступа: $item"; had_error=1; }
    done < <(find "$dir" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    if [ "$had_error" -eq 0 ]; then
        ok "Очищено: $dir (~${mb} MB)"
        TOTAL_MB=$(( TOTAL_MB + mb ))
    fi
}

START_FREE=$(df -k / | awk 'NR==2 {print $4}')

hr
if [ "$DRY_RUN" -eq 1 ]; then
    log "${BOLD}🔍 mac_cleanup.sh v4.0 — Режим анализа (dry-run)${NC}"
else
    log "${BOLD}🧹 mac_cleanup.sh v4.0 — Deep & Safe Clean${NC}"
fi
log "$(date '+%d.%m.%Y %H:%M:%S')"
hr

# ════════════════════════════════════════════════════════════
section "1. Кэши пользователя и контейнеров"
# ════════════════════════════════════════════════════════════
info "~/Library/Caches..."
# FIX: < <(find ...) вместо find ... | while — pipe создавал subshell,
# из-за чего TOTAL_MB всегда оставался 0 в финальном отчёте.
while IFS= read -r -d '' d; do
    safe_rm "$d"
done < <(find ~/Library/Caches -mindepth 1 -maxdepth 1 -print0 2>/dev/null)

info "Кэши в песочницах (Containers)..."
while IFS= read -r -d '' d; do
    safe_rm "$d"
done < <(find ~/Library/Containers/*/Data/Library/Caches -mindepth 1 -maxdepth 1 -print0 2>/dev/null)

# ════════════════════════════════════════════════════════════
section "2. Браузеры"
# ════════════════════════════════════════════════════════════
BROWSER_CACHES=(
    "Library/Caches/com.apple.Safari"
    "Library/Caches/Google/Chrome"
    "Library/Caches/com.google.Chrome"
    "Library/Caches/BraveSoftware/Brave-Browser"
    "Library/Caches/com.microsoft.edgemac"
    "Library/Caches/Firefox"
    "Library/Caches/org.mozilla.firefox"
    "Library/Caches/com.operasoftware.Opera"
)
for rel in "${BROWSER_CACHES[@]}"; do
    safe_clear "$HOME/$rel"
done

# ════════════════════════════════════════════════════════════
section "3. Разработка и IDE"
# ════════════════════════════════════════════════════════════
info "Xcode DerivedData, Archives, Simulator Caches..."
safe_clear ~/Library/Developer/Xcode/DerivedData
safe_clear ~/Library/Developer/Xcode/Archives
safe_clear ~/Library/Developer/CoreSimulator/Caches

info "Cursor IDE..."
safe_clear ~/Library/Application\ Support/Cursor/CachedData
safe_clear ~/Library/Application\ Support/Cursor/logs
safe_clear ~/.cursor-server/data/Machine/logs

info "Python — кэши только в явных директориях (не весь HOME)..."
# FIX: убрали find ~ -type f -name "*.pyc" -delete — рекурсия по всему HOME
# медленна, опасна для активных venv, и уже покрывается секцией пакетных менеджеров.
while IFS= read -r -d '' d; do
    safe_rm "$d"
done < <(find ~/Library/Caches ~/.cache -maxdepth 3 -name "__pycache__" -type d -print0 2>/dev/null)
if command -v pip3 &>/dev/null && [ "$DRY_RUN" -eq 0 ]; then
    pip3 cache purge 2>/dev/null && ok "pip3 cache purge" || true
fi

# ════════════════════════════════════════════════════════════
section "4. Пакетные менеджеры"
# ════════════════════════════════════════════════════════════
if command -v brew &>/dev/null && [ "$DRY_RUN" -eq 0 ]; then
    info "Homebrew cleanup..."
    brew cleanup --prune=all -q 2>/dev/null && ok "brew cleanup" || warn "brew cleanup не удался"
fi

safe_clear ~/.npm/_cacache
safe_clear ~/Library/Caches/npm
safe_clear ~/Library/Caches/node-gyp
safe_clear ~/.yarn/berry/cache
safe_clear ~/.pnpm-store

# ════════════════════════════════════════════════════════════
section "5. Аудио, DAW и медиа"
# ════════════════════════════════════════════════════════════
safe_clear ~/Library/Caches/Ableton
safe_clear ~/Library/Caches/Image-Line
safe_clear ~/Library/Application\ Support/GarageBand/Working\ Copies
safe_rm    ~/Library/Caches/com.apple.audiounits.cache

# Ротация сжатых логов медиа-серверов (только *.gz и *.1, не активные логи)
if [ "$DRY_RUN" -eq 0 ]; then
    sudo find /var/log/nginx /var/log/icecast2 /var/log/liquidsoap /var/log/ffmpeg \
        -type f \( -name "*.gz" -o -name "*.1" \) -delete 2>/dev/null || true
fi

# ════════════════════════════════════════════════════════════
section "6. Гейминг"
# ════════════════════════════════════════════════════════════
safe_clear ~/Library/Application\ Support/Steam/appcache
safe_clear ~/Library/Application\ Support/Steam/steamapps/shadercache

# ════════════════════════════════════════════════════════════
section "7. Системное обслуживание"
# ════════════════════════════════════════════════════════════
if [ "$DRY_RUN" -eq 0 ]; then
    info "Встроенные maintenance scripts..."
    sudo periodic daily weekly monthly
    ok "Готово"

    info "Сброс DNS-кэша..."
    sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder && ok "DNS-кэш сброшен"
fi

info "Очистка корзины..."
safe_clear ~/.Trash

# Корзины на внешних томах — только папка текущего пользователя, без sudo
UID_STR=$(id -u)
while IFS= read -r -d '' trash; do
    safe_clear "$trash"
done < <(find /Volumes -maxdepth 3 -path "*/.Trashes/$UID_STR" -type d -print0 2>/dev/null)

# ── Агрессивный режим (opt-in: --aggressive) ─────────────────
# FIX: sudo log erase --all и sudo purge перенесены сюда.
# По умолчанию не запускаются — слишком разрушительны для
# диагностики и производительности сразу после чистки.
if [ "$AGGRESSIVE" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
    section "Агрессивный режим (--aggressive)"
    warn "Удаление Unified Log (необратимо для диагностики)..."
    sudo log erase --all 2>/dev/null && ok "Unified Log очищен" || warn "Не удалось очистить Unified Log"

    info "Сброс файлового кэша из RAM (sudo purge)..."
    sudo purge && ok "RAM освобождена" || warn "purge не удался"
fi

# ════════════════════════════════════════════════════════════
section "Финальный отчёт"
# ════════════════════════════════════════════════════════════
END_FREE=$(df -k / | awk 'NR==2 {print $4}')
ACTUALLY_FREED=$(( (END_FREE - START_FREE) / 1024 ))

hr
if [ "$DRY_RUN" -eq 1 ]; then
    log "${BOLD}📊 Анализ завершён — ничего не удалено${NC}"
    log "💾 Можно освободить: ~${TOTAL_MB} MB"
    log "   Для реальной чистки запустите без --dry-run"
else
    log "${BOLD}✅ Чистка завершена!${NC}"
    log "💾 Фактически освобождено (df /): ~${ACTUALLY_FREED} MB"
    log "📊 Учтено скриптом:               ~${TOTAL_MB} MB"
    osascript -e "display notification \"Освобождено ~${ACTUALLY_FREED} MB\" with title \"🧹 Чистка завершена\" subtitle \"mac_cleanup v4.0\"" 2>/dev/null || true
fi
hr

exit 0
