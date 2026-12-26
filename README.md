# Kristaliya (Godot 4.3 — iOS Offline Port)

Готовый стартовый проект с главным меню, перенесённым по иерархии `Main.unity` (разрешение `1920x1080`, боковая панель `Sidebar`, `Content`, диалоги `MatchmakingConfirmationDialog` и `MatchmakingFailDialog`).

## Сборка IPA через GitHub Actions
Workflow `.github/workflows/build-ios.yml` настроен 1-в-1 под:
- Godot `4.3-stable`
- Export preset: `iOS`
- Export path: `build/ios/Kristaliya.xcodeproj`
- Scheme: `Kristaliya`
- IPA: `Kristaliya.ipa`

## Куда положить вытащенные ассеты из Unity
- `assets/ui/background.png` — фон главного меню (подхватится автоматически)
- `assets/ui/` — иконки кнопок сайдбара (Play, Inventory, Clan, Friends, Settings, Messages)
- `assets/fonts/` — шрифты меню
