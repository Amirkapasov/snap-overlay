# SnapOverlay (macOS)

Минималистичный фоновый оверлей для macOS без рамки, фона, теней и иконки в строке меню. По одиночному нажатию клавиши делает скриншот экрана, отправляет его в OpenRouter (`qwen/qwen3.7-flash`) и выводит краткий ответ полупрозрачным текстом поверх окон.

## Возможности
- Полностью прозрачное, неблокирующее окно без границ и теней.
- Отсутствие иконки в верхнем меню (Dock / Menu Bar) для незаметной работы.
- Умный перехват одиночных тапов модификаторов (с защитой от системных шорткатов вроде `Cmd+C`, `Cmd+V`, `Cmd+Tab`).
- Хранение API-ключей в macOS Keychain.

## Управление
| Действие | Горячая клавиша |
|---|---|
| Сделать снимок и получить ответ | Короткий тап **`Control`** |
| Скрыть / показать оверлей | Короткий тап **`Command`** |

## Требования
- macOS
- Xcode Command Line Tools (`xcode-select --install`)
- API-ключ [OpenRouter](https://openrouter.ai/)

## Установка и сборка

```bash
git clone [https://github.com/Amirkapasov/snap-overlay.git](https://github.com/Amirkapasov/snap-overlay.git)
cd snap-overlay
chmod +x build.sh
./build.sh
