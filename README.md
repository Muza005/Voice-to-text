# Voice to text

Диктовка, перефраз, перевод и исправление текста через OpenAI. Windows 10/11 и Linux.

- Техническое задание: [docs/SPEC.md](docs/SPEC.md)
- План работ: [docs/ROADMAP.md](docs/ROADMAP.md)
- Дизайн и анимации: `design/`, макет https://claude.ai/artifact/VCLCJqBCHe8CRKdn55mTnq

## Сборка

Нужны Qt 6.8+ (Quick, QuickControls2, Sql, Network, Svg, LinguistTools), CMake 3.25+, Ninja.
QtKeychain берётся из системы, а если его нет, скачивается при сборке (на Linux для него нужен libsecret).

```sh
cmake --preset dev
cmake --build --preset dev
ctest --preset dev
./build/dev/src/voicetotext
```

Сборки для Windows и Linux собирает GitHub Actions при каждом пуше: вкладка Actions, раздел Artifacts.

## Устройство

| Папка | Что внутри |
|---|---|
| `src/core` | Настройки |
| `src/infra` | База истории с миграциями, ключ OpenAI в системном хранилище, проверка ключа |
| `src/platform` | Автозапуск, сведения о компьютере для выбора уровня анимаций |
| `src/motion` | Пружинный движок из `design/prototype/kit.js` |
| `src/app` | Запуск, трей, один экземпляр программы, иконки |
| `src/ui/qml` | Интерфейс |
| `translations` | Русский перевод (исходные строки на английском) |
| `tests` | Тесты |
