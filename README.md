# MacCacheCleaner (macOS ARM)

Графическая утилита для macOS (Apple Silicon), которая:
- анализирует занятое место по типам мусорных файлов,
- показывает объем по каждой категории,
- позволяет выбрать, какие категории очищать,
- выполняет безопасную очистку только по белому списку путей.

## Дизайн (Stitch)

- Дизайн интегрирован из экспорта `stitch.zip`:
  - `stitch/dashboard_refined`
  - `stitch/analysis_refined`
  - `stitch/confirmation_refined`
  - `stitch/app_states`
- Применены:
  - двухпанельный макет (sidebar + main),
  - dashboard-карточки и рекомендации,
  - экран анализа категорий с переключателями,
  - модальное подтверждение удаления,
  - состояния `loading / empty / error`.

## Категории очистки

- Кэши пользователя (`~/Library/Caches`)
- Кэши контейнеров приложений (`~/Library/Containers/*/Data/Library/Caches`)
- Артефакты разработки (Xcode/Cursor)
- Кэши браузеров (Safari/Chrome/Edge/Firefox/Brave)
- Кэши пакетных менеджеров (pip/npm/yarn/Homebrew)
- Логи и диагностика пользователя
- Корзина (локальная и корзины внешних томов для текущего пользователя)

## Безопасность

- Удаление выполняется только внутри заранее разрешенных путей (whitelist).
- Для каталогов чистится содержимое, а не удаляется сам корневой каталог категории.
- Нет `sudo` и нет системных разрушительных операций типа `log erase --all`.

## Требования

- macOS 14+
- Apple Silicon (arm64)
- Swift 6.1+

## Сборка

```bash
swift build
```

## Запуск

```bash
swift run MacCacheCleaner
```

Если для части путей видите предупреждения доступа, добавьте приложению Full Disk Access в:
`System Settings -> Privacy & Security -> Full Disk Access`.

## Сборка DMG установщика

1. Соберите релизный бинарь:

```bash
swift build -c release
```

2. Соберите `.dmg` (версия опциональна):

```bash
./build_dmg.sh 1.0.0
```

Готовый файл появится по пути:
`dist/MacCacheCleaner-1.0.0.dmg`

Последняя собранная версия в проекте:
`dist/MacCacheCleaner-1.1.1.dmg`

## Файлы проекта

- `Package.swift`
- `Sources/MacCacheCleaner/MacCacheCleanerApp.swift`
- `Sources/MacCacheCleaner/ContentView.swift`
- `Sources/MacCacheCleaner/CleanerViewModel.swift`
- `Sources/MacCacheCleaner/CleanupEngine.swift`
- `Sources/MacCacheCleaner/Models.swift`
- `build_dmg.sh`
- `SCRIPT_AUDIT.md` — детальный аудит старого `mac_cleanup.sh`
