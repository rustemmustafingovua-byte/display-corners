# Display Corners

[![Build](https://github.com/rustemmustafingovua-byte/display-corners/actions/workflows/build.yml/badge.svg)](https://github.com/rustemmustafingovua-byte/display-corners/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/rustemmustafingovua-byte/display-corners)](https://github.com/rustemmustafingovua-byte/display-corners/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Репозиторий:** https://github.com/rustemmustafingovua-byte/display-corners
**Последний релиз:** https://github.com/rustemmustafingovua-byte/display-corners/releases/latest

Лёгкая фоновая утилита для macOS: рисует **небольшие чёрные скруглённые уголки на всех четырёх углах каждого подключённого экрана** — сверху и снизу, во всех приложениях и на всех рабочих столах. Форма простая круговая, радиус фиксированный (по умолчанию 14 pt), на глаз не подбирается и не зависит от системного контура панели.

## Поведение

- старт при входе в систему и автоподъём после падения — LaunchAgent с `KeepAlive`/`RunAtLoad`;
- не в Dock — `LSUIElement` + `.accessory`;
- клики проходят насквозь (`ignoresMouseEvents`), активные углы не перехватываются;
- не попадает в скриншоты, запись и демонстрацию экрана — `sharingType = .none`;
- в простое нет таймеров и опросов: только уведомления `NSWorkspace`/`NSApplication`;
- в полноэкранном приложении углы прячутся **только на том экране**, где оно работает, и возвращаются после выхода;
- каждое окно приклеено к стеклу своего экрана: `canJoinAllSpaces` + `stationary` + уровень `.screenSaver`, при свайпе между спейсами не уезжает вместе со столом;
- приватные API (`SLSSpaceGetType`/`SLSGetActiveSpace`) используются только для уточнения полноэкранного состояния и **не обязательны**: если символ исчез, работает публичный fallback на `CGWindowList`.

## Настройка радиуса

```bash
DISPLAY_CORNERS_RADIUS=20 ~/Library/Application\ Support/DisplayCorners/DisplayCorners.app/Contents/MacOS/DisplayCorners
```

или в отладочном режиме: `./scripts/ctl.sh debug 20`. Диапазон 1–64 pt.

## Релиз

Готовые артефакты собираются командой `./scripts/package.sh`:

- `dist/DisplayCorners-1.0.dmg`
- `dist/DisplayCorners-1.0.tar.gz`

Внутри — `.app`, `install.sh`, `README.md`, `scripts/ctl.sh` и шаблон LaunchAgent. Установка из распакованного архива: `./install.sh`.

## Управление

```bash
./scripts/ctl.sh build      # собрать .app
./scripts/ctl.sh install    # собрать, поставить LaunchAgent, запустить
./scripts/ctl.sh status     # статус процесса и агента
./scripts/ctl.sh restart    # перезапустить (kickstart)
./scripts/ctl.sh stop       # остановить
./scripts/ctl.sh uninstall  # удалить агент и приложение
./scripts/ctl.sh debug 14   # яркие розовые углы, видны в скриншотах
./scripts/ctl.sh verify 14  # полная самопроверка
```

Отладочный режим включает видимость окна для скриншотов (`sharingType = .readOnly`), розовый цвет и лог в `~/.local/state/display-corners/debug.log`.

## Самопроверка

`scripts/verify.sh` делает скриншоты в `tests/captures/` и проверяет 14 assertion-ов:

| Проверка | Результат |
|---|---|
| базовый кадр без оверлея — розовых углов нет | PASS |
| попиксельное совпадение нижних клиньёв с круговой кривой и зеркальность | PASS |
| скрытие углов, когда полноразмерное окно активно | PASS |
| возврат углов после выхода из полноэкранного | PASS |
| 5 кадров в Mission Control / при переключении спейсов — углы на месте | PASS |
| восстановление после `kill -9` (LaunchAgent KeepAlive) | PASS |
| простой CPU (дельта `ps -o time`) | PASS (0.00 с за 3 с) |
| по одному оверлею на каждый экран, `sharing=0`, уровень 1000 | PASS |

Розовые клинья в отладочном кадре видны и сверху, и снизу; `tests/check.py` проверяет нижнюю пару как эталон формы.

## Файлы

- `Sources/DisplayCorners/CornerOverlayView.swift` — четыре клина,ircular-дуга;
- `Sources/DisplayCorners/CornerWindowController.swift` — по одному окну на каждый экран, спейсы, sharing, радиус;
- `Sources/DisplayCorners/FullscreenWatcher.swift` — событийное обнаружение полноэкранного режима **для каждого display ID**;
- `Sources/DisplayCorners/Log.swift`, `main.swift`;
- `LaunchAgent/com.local.display-corners.plist`, `Info.plist`, `scripts/`, `tests/` (включая `window_info.swift` — метаданные окон).
