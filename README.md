# Display Corners

Лёгкая фоновая утилита для macOS: рисует **небольшие чёрные скруглённые уголки на всех четырёх углах встроенного экрана** — сверху и снизу. Форма простая круговая, радиус фиксированный (по умолчанию 14 pt), на глаз не подбирается и не зависит от системного контура панели.

## Поведение

- старт при входе в систему и автоподъём после падения — LaunchAgent с `KeepAlive`/`RunAtLoad`;
- не в Dock — `LSUIElement` + `.accessory`;
- клики проходят насквозь (`ignoresMouseEvents`), активные углы не перехватываются;
- не попадает в скриншоты, запись и демонстрацию экрана — `sharingType = .none`;
- в простое нет таймеров и опросов: только уведомления `NSWorkspace`/`NSApplication`;
- в полноэкранном приложении углы прячутся и возвращаются после выхода;
- окно приклеено к стеклу: `canJoinAllSpaces` + `stationary` + уровень `.screenSaver`, при свайпе между спейсами не уезжает вместе со столом;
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

`scripts/verify.sh` делает скриншоты в `tests/captures/` и проверяет 11 assertion-ов:

| Проверка | Результат |
|---|---|
| базовый кадр без оверлея — розовых углов нет | PASS |
| попиксельное совпадение нижних клиньёв с круговой кривой и зеркальность | PASS |
| скрытие углов, когда полноразмерное окно активно | PASS |
| возврат углов после выхода из полноэкранного | PASS |
| 5 кадров в Mission Control / при переключении спейсов — углы на месте | PASS |
| восстановление после `kill -9` (LaunchAgent KeepAlive) | PASS |
| простой CPU (дельта `ps -o time`) | PASS (0.00 с за 3 с) |

Розовые клинья в отладочном кадре видны и сверху, и снизу; `tests/check.py` проверяет нижнюю пару как эталон формы.

## Файлы

- `Sources/DisplayCorners/CornerOverlayView.swift` — четыре клина,ircular-дуга;
- `Sources/DisplayCorners/CornerWindowController.swift` — окно, спейсы, sharing, встроенный экран, радиус;
- `Sources/DisplayCorners/FullscreenWatcher.swift` — событийное обнаружение полноэкранного режима;
- `Sources/DisplayCorners/Log.swift`, `main.swift`;
- `LaunchAgent/com.local.display-corners.plist`, `Info.plist`, `scripts/`, `tests/`.
