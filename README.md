# Kristaliya — Godot 4.3 (iOS IPA via GitHub Actions)

Проект на **Godot 4.3-stable** (рендерер `Mobile`), полностью подогнанный под ваш GitHub Actions workflow `.github/workflows/build-ios.yml` (файл сохранён 1в1 без изменений).

## Структура сцен
1. `res://scenes/splash_level_infinite.tscn` — экран логотипов **Level Infinite / Lightspeed Studios / Unreal Engine** (плавное появление и затухание).
2. `res://scenes/splash_krafton.tscn` — экран логотипа **KRAFTON** с плавным зумом.
3. `res://scenes/loading_keyart.tscn` — экран проверки обновлений и ресурсов с анимированным прогресс-баром (`Проверка обновлений...` → `Подготовка ресурсов...` → `Проверка ресурсов...`), мерцанием полосы, кнопками **Включить уведомления** и **Аудио**.
4. `res://scenes/loading_erangel.tscn` — экран загрузки с парашютами (Эрангель), живым процентом `0% → 100%`, актуальным временем UTC и вращающимся кольцом со шлемом.
5. `res://scenes/main_menu.tscn` — **3D главное меню** с полным HUD:
   - Фон: `assets/models/lobby.glb` (3D лобби)
   - Персонаж: `assets/models/character.glb` (Flame Wraith Set) в центре с процедурной idle-анимацией дыхания и вращением по свайпу на iPhone
   - Оружие: `assets/models/m4_glacier.glb` (M4A1 Glacier) расположено по диагонали на уровне груди
   - Полный HUD 1в1: `〖 LUCIFER 〗`, `Особенности FLASH` (бегущая строка), отряд `2/86`, `Загрузка`, `PRIME NEW`, `G 1152`, `UC 0 +`, `CRAZY CHICKEN DAY` (плавающая анимация), `Вернувшийся`, `Chicko's Loot`, `GILT Миравикс`, `SALE / RP`, `События`, `Согласно языку`, карточка `Эрангель`, жёлтая кнопка `НАЧАТЬ` с бликом, бегущая строка чата отряда, `КЛАН`, `S33/СЕЗОН`, `КАРТЫ`, `ИНВЕНТАРЬ`, почта и живой UTC статус-бар.

## Как собрать `Kristaliya.ipa` на GitHub
1. Создайте новый репозиторий на GitHub (ветка `main`).
2. Распакуйте содержимое архива `Kristaliya_Godot43_iOS.zip` в **корень** репозитория так, чтобы `project.godot`, `export_presets.cfg`, `icon.png` и папка `.github/workflows/build-ios.yml` находились на верхнем уровне.
3. Сделайте `git add . && git commit -m "Kristaliya Godot 4.3 iOS" && git push -u origin main`.
4. Откройте вкладку **Actions** на GitHub — запустится сборка `Build iOS IPA (Godot 4.3)`.
5. После завершения скачайте артефакт **`Kristaliya-iOS-IPA`** (`Kristaliya.ipa`).

## Важно про тонкую подгонку 3D-позы оружия
В файле `character.glb` скелет использует кости Mixamo (`mixamorig*`) без встроенных ключей анимации. Поэтому дыхание и хват оружия выполнены процедурно в `scripts/main_menu_3d.gd`. Если после первого запуска в редакторе Godot захотите сдвинуть M4 Glacier на пару сантиметров или повернуть угол локтей, измените значения в `scripts/main_menu_3d.gd`:
- `weapon_anchor.position = Vector3(0.02, 1.24, 0.20)`
- `weapon_anchor.rotation_degrees = Vector3(-8.0, 108.0, -18.0)`

## Аудио
Кнопка **Аудио** уже подключена к шине `Master` (`AudioServer.set_bus_mute`). При необходимости вы можете добавить свою музыку/SFX в папку `assets/audio/`.
