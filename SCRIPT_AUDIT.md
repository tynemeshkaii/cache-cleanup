# Аудит `mac_cleanup.sh` (v3.0)

Дата аудита: 2026-03-07

## Краткий вердикт

Скрипт рабочий, но в текущем виде **не является полностью безопасным** для регулярного автозапуска и **не дает полной управляемой очистки** macOS. Есть полезные блоки (кэши пользователя и контейнеров), но присутствуют рискованные и слабо контролируемые операции.

## Что сделано хорошо

- Включен безопасный режим Bash: `set -euo pipefail` ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:7)).
- Используется логирование и секции, что улучшает трассировку действий ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:18)).
- Очистка `~/Library/Caches` и контейнерных кэшей покрывает большой пласт реального мусора ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:58), [mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:64)).

## Критичные/серьезные проблемы

1. Ложные сообщения об успешном удалении
- В `safe_rm` удаление выполняется с `rm`/`sudo rm`, но при любой ошибке срабатывает `|| true`, после чего всегда пишется `ok "Удалено..."` ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:33), [mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:34)).
- Итог: пользователь может видеть "Удалено", хотя файл фактически остался.

2. Потенциально опасная массовая очистка в HOME
- `find ~ -type f -name "*.pyc" -delete` и `find ~ -type d -name "__pycache__" -exec rm -rf {} +` обходят **весь** домашний каталог ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:78), [mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:79)).
- Это может затронуть активные проекты, рабочие виртуальные окружения и увеличить риск ошибок/тормозов при первом запуске приложений после чистки.

3. Агрессивные root-действия без granular control
- `sudo log erase --all` удаляет unified logs целиком ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:113)).
- `sudo rm -rf /Volumes/*/.Trashes/*` удаляет корзины на всех томах ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:121)).
- Такие команды могут конфликтовать с политиками аудита/forensics и должны быть строго opt-in.

## Средние проблемы корректности

1. Неиспользуемая/недоделанная интерактивность
- Есть функция `ask`, но она нигде не используется; кроме того, она опирается на переменную `prompt`, которая не задается внутри функции ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:39)).

2. Метрическая несогласованность
- `TOTAL_MB` увеличивается в `safe_rm`, но итоговый отчет показывает `ACTUALLY_FREED` через `df` ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:46), [mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:132)).
- Переменная `TOTAL_MB` фактически не влияет на финал и может вводить в заблуждение.

3. Часть операций не связана с освобождением диска
- `dscacheutil -flushcache`, `killall -HUP mDNSResponder` и `purge` в основном про runtime-состояние сети/памяти, а не очистку мусора на диске ([mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:116), [mac_cleanup.sh](/Users/pesnya/Documents/cache_cleanup/mac_cleanup.sh:125)).

## Проблемы полноты и UX

- Нет анализа размера **по категориям** до удаления.
- Нет выбора категорий (все делается пакетно).
- Нет режима `dry-run`/предпросмотра.
- Нет контроля "удалять только старше N дней" для логов/временных файлов.
- Нет учета ограничений TCC (Full Disk Access) и явных сообщений по denied-путям.

## Рекомендации по исправлению скрипта

1. Разделить на режимы:
- `--analyze` (только расчет объемов).
- `--clean <category>` (точечная очистка).
- `--dry-run` (без удаления, только список и объем).

2. Убрать ложные `ok` при ошибках:
- Писать `ok` только после реального успеха `rm`.
- Ошибки выводить в отдельный блок отчета.

3. Сделать рискованные root-операции явным opt-in:
- `--erase-unified-logs`
- `--clean-external-trash`

4. Сузить область python-cleanup:
- Чистить только выбранные директории разработки, а не весь `$HOME`.

5. Добавить белый список путей и защиту от удаления вне него.

## Итоговая оценка

- Корректность: 6/10
- Безопасность: 4/10
- Полнота и управляемость: 5/10
- Для продакшен-использования без доработок: **не рекомендуется**
