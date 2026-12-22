# NYC (Nightfall) — Godot 4.3 Mobile Minecraft Clone

Готовый проект на **Godot 4.3-stable**, настроенный точно под ваш GitHub Actions workflow (`build-ios.yml`):
- Имя Xcode-проекта: `build/ios/Nightfall.xcodeproj`
- Отображаемое имя на iPhone/iPad: `NYC`
- Bundle ID: `app.blackberry9622.topaz6758`
- Ориентация: только Landscape
- Чёрный Launch Screen без логотипа Godot

## Что внутри
- Процедурный воксельный мир (чанки `16×64×16`) с биомами (равнины, пустыня, снежные горы), деревьями, водой, пещерами и рудами (уголь, железо, золото, алмазы).
- Оптимизированный face-culled рендер (отдельные solid и transparent меши) с процедурным пиксельным атласом (`assets/textures/blocks.png`).
- 21 тип блоков с выбором через хотбар и полное меню инвентаря (`...`).
- Мобильное мультитач-управление: левый джойстик, правая зона обзора, кнопки `BREAK`, `PLACE`, `JUMP`, `FLY` / `DOWN`, `MENU`.
- Цикл дня и ночи, сохранение/загрузка мира в `user://world_save.json` и процедурные звуки (`assets/sfx/`).

## Как собрать IPA через GitHub Actions
1. Распакуйте архив в корень вашего репозитория (включая скрытую папку `.github/workflows/build-ios.yml`).
2. Добавьте в **Settings → Secrets and variables → Actions** три секрета:
   - `IOS_P12_BASE64`
   - `IOS_P12_PASSWORD`
   - `IOS_PROFILE_BASE64`
3. Запустите workflow **Build Godot iOS IPA** (`workflow_dispatch`).
4. Скачайте артефакт `godot-ios-ipa`.
