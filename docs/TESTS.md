# Проверка сборки 0.10

Запуск в Godot 4.7.2 под Linux охватывает **25 наборов, 779 проверок**. 23 набора без дисплея отвечают за 689 проверок, два теста касаний под Xvfb добавляют ещё 90. Наборы запускаются на исходном проекте и повторно из ресурсов подписанного APK в настольном Godot. Фиксированный шаг в тестах не измеряет FPS на телефоне.

| Файл | Что проверяет | Пройдено |
|---|---|---:|
| [session_test.gd](../tests/session_test.gd) | Настройки, профили и потеря фокуса | 14 |
| [terrain_test.gd](../tests/terrain_test.gd) | Высоты, стыки сетки, подъём, овраг и возвращение к игроку | 18 |
| [flight_test.gd](../tests/flight_test.gd) | Полёт и угловые скорости | 15 |
| [campaign.gd](../tests/campaign.gd) | Задания и повторный вылет | 52 |
| [traffic.gd](../tests/traffic.gd) | Движение транспорта | 18 |
| [endless.gd](../tests/endless.gd) | Бесконечный режим | 38 |
| [osd_test.gd](../tests/osd_test.gd) | Телеметрия и состояние камеры | 48 |
| [layout_test.gd](../tests/layout_test.gd) | Разные пропорции экрана | 16 |
| [horizon_test.gd](../tests/horizon_test.gd) | Искусственный горизонт | 11 |
| [forest_start_test.gd](../tests/forest_start_test.gd) | Лесной старт и повторы | 81 |
| [village_test.gd](../tests/village_test.gd) | Дома и проёмы | 61 |
| [scouts_test.gd](../tests/scouts_test.gd) | Персонажи и видимость | 29 |
| [hiding_test.gd](../tests/hiding_test.gd) | Смена укрытия | 8 |
| [fall_test.gd](../tests/fall_test.gd) | Анимация падения | 20 |
| [blast_test.gd](../tests/blast_test.gd) | Эффект взрыва и счёт | 32 |
| [scene_test.gd](../tests/scene_test.gd) | Переходы между сценами | 26 |
| [damage_test.gd](../tests/damage_test.gd) | Повреждение стен и крыши | 36 |
| [camp_test.gd](../tests/camp_test.gd) | Столкновения в лагере | 24 |
| [player_test.gd](../tests/player_test.gd) | Лечение, инвентарь и запуск | 39 |
| [foot_round_test.gd](../tests/foot_round_test.gd) | Пеший раунд и возрождение | 14 |
| [audio_test.gd](../tests/audio_test.gd) | Воспроизведение записей, громкость и тон при разгоне, пауза | 21 |
| [scenery_test.gd](../tests/scenery_test.gd) | Доступность площадки, столкновения, дороги и сооружения | 15 |
| [workshop_test.gd](../tests/workshop_test.gd) | Магазин, опоры и камеры КВН, Vampire, возврат, режимы миномёта и склад | 53 |
| [touch_test.gd](../tests/touch_test.gd) | Сенсорный ввод дрона | 59 |
| [foot_touch_test.gd](../tests/foot_touch_test.gd) | Мультитач пешего режима | 31 |

## Повторный запуск в Linux

Выполняй команды из корня проекта. Скрипт сам импортирует ресурсы и изолирует настройки каждого теста во временном каталоге.

```bash
bash scripts/test.sh --headless
bash scripts/test.sh
```

Если рабочий стол недоступен, но установлены Xvfb и xauth, полную проверку можно запустить так.

```bash
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a bash scripts/test.sh
```

Если исполняемый файл движка называется godot4, добавь перед командой `GODOT_BIN=godot4`. Журналы с ошибками Godot считаются провалом даже при нулевом коде выхода.

У APK проверены контрольная сумма, содержимое архива, подписи v2/v3 и выравнивание на 16 КиБ. При переходе с 0.9 на 0.10 сохранились идентификатор пакета и сертификат. Проверки на телефоне перечислены в [ANDROID.md](ANDROID.md).


## Дополнительные прогоны

Вне основного счётчика для версии 0.9 проверены [позы пальцев и целостность анимации](../scripts/check_hands.gd), а также [постоянство пород при смене графики](../scripts/check_trees.gd). Оба сценария требуют импортированного проекта. Для второго нужен дисплей.

```bash
godot --headless --script "$PWD/scripts/check_hands.gd"
godot --resolution 520x240 --audio-driver Dummy --script "$PWD/scripts/check_trees.gd"
```
