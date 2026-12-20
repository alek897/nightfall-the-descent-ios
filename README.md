# KINGSTOR — аналог App Store для iPhone на Godot 4.3

Полный проект iOS-приложения **KINGSTOR** на **Godot Engine 4.3-stable** с портретной версткой, поддержкой Safe Area (Dynamic Island / чёлка), тёмной/светлой темой, пружинными анимациями и готовым GitHub Actions workflow для сборки `.ipa`.

## Что внутри
- `project.godot` — настройки Godot 4.3 под iPhone (`393×852`, Portrait, `canvas_items`, Mobile renderer).
- `export_presets.cfg` — готовый пресет экспорта iOS под автоматическую подстановку Team ID, Bundle ID и UUID профиля.
- `.github/workflows/build-kingstor-ios.yml` — адаптированный workflow сборки **KINGSTOR iOS IPA** на `macos-15`.
- `icon.png` — иконка приложения `1024×1024`.
- `assets/icons/` — 12 векторно-стилизованных иконок приложений и игр.
- `scenes/Main.tscn` — главная сцена приложения.
- `scripts/StoreState.gd` — autoload-хранилище каталога, прогресса загрузок, темы и сохранения состояния в `user://kingstor_state.cfg`.
- `scripts/UIUtils.gd` — хелперы iOS-стилей, градиентных баннеров и пружинной анимации нажатий.
- `scripts/GetButton.gd` — анимированная кнопка `ЗАГРУЗИТЬ` → круговой индикатор загрузки с кнопкой «стоп» → `ОТКРЫТЬ` / `ОБНОВИТЬ`.
- `scripts/Main.gd` — 5 вкладок (`Сегодня`, `Игры`, `Приложения`, `Arcade`, `Поиск`), карточка деталей с каруселью скриншотов и отзывами, шторка аккаунта с обновлением всех приложений и переключением темы.

## Как собрать `.ipa` через GitHub Actions
1. Загрузите содержимое архива в корень нового репозитория GitHub (включая скрытую папку `.github/workflows/build-kingstor-ios.yml`).
2. Перейдите в **Settings → Secrets and variables → Actions** и добавьте секреты:
   - `IOS_P12_BASE64` — ваш `.p12`-сертификат, закодированный в Base64.
   - `IOS_P12_PASSWORD` — пароль от `.p12`.
   - `IOS_PROFILE_BASE64` — ваш `.mobileprovision`-профиль, закодированный в Base64.
3. Откройте вкладку **Actions → Build KINGSTOR iOS IPA → Run workflow**.
4. После успешной сборки скачайте готовый `.ipa` из блока **Artifacts** (`kingstor-ios-ipa`).

## Важно про ограничения iOS
На обычных iPhone (без jailbreak или специальных прав Apple/DMA) стороннее приложение не может само устанавливать другие `.ipa`-файлы. Поэтому в KINGSTOR реализована полная интерактивная симуляция загрузки, установки, обновлений, хранения состояния и запуска приложений.
