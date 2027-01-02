# Карта проекта для разработчика

[Назад к игре](../README.md) · [Инструкции для Codex](../AGENTS.md) · [Памятка 1.6.4](pilot-guide-1.6.4.pdf) · [Смешанный бой](../reports/1.7.0.md) · [Проверки 1.7.1](../reports/1.7.1.md)

## Первая рабочая копия

```bash
git clone --branch skylon --single-branch https://github.com/fsbrussiafederationn-cpu/Skylon-site.git Pozyvnoy
cd Pozyvnoy
git branch --show-current
godot --version
godot --headless --import
```

Если Codex уже открыл корень игры, начинайте с проверки текущей ветки. Версия движка для этой ревизии — Godot 4.7.2 Standard. Зависимости игры хранятся в Git, включая сцены, текстуры, звук, шрифты, рельеф и траектории. Для запуска после клонирования не требуется подключать Git LFS, получать архивы или запускать генераторы.

Запуск с графикой — `godot --path .` или F5 в редакторе. Сначала открывается [заставка](../lobby/ident.tscn) с Су-57. Её можно пропустить касанием экрана. При запуске [main.tscn](../main.tscn) напрямую откроется меню пилота. Для отдельного осмотра рельефа откройте `survey.tscn` и нажмите F6. Сцена `valley.tscn` содержит мир без игровой камеры и HUD.

## Как проходит вылет

1. [lobby/ident.gd](../lobby/ident.gd) считывает громкость активного профиля и заранее загружает [main.tscn](../main.tscn). После заставки эта сцена запускает [main.gd](../main.gd). Функция `_ready()` восстанавливает профиль и подключает интерфейс.
2. [lobby/screen.gd](../lobby/screen.gd) обрабатывает меню и ангар. В [sortie/plan.gd](../sortie/plan.gd) собраны выбор модулей, пресеты и прогресс исследований.
3. В `main.gd` функция `launch()` подключает нужные системы для текущего режима. В `_physics_process()` обновляется симуляция, в `_follow()` — камера. При проверке обращайте внимание на обучение, паузу и возобновление вылета.
4. После завершения через `_finish()` и при возврате через `to_menu()` проверяйте повторный старт. Награда за одну попытку не должна выдаваться повторно.

## Где вносить изменения

В последнем столбце указаны имена скриптов в [verification](../verification). Для имени `flight` запускайте `flight_test.gd`. Для `physics_stress.gd` используйте полное имя.

| Задача | Точки входа | Проверки |
|---|---|---|
| Заставка, переход в меню и звук | `lobby/ident.gd`, `lobby/dawn.gdshader`, `sound/audio.gd`, `sound/soundscape.gd` | `ident`, `cold_start`, `soundscape`, `mixer` |
| Модели и лётные параметры 17 машин | `fleet/catalog.gd`, `planes/aircraft.gd`, `fleet/rotors/model.gd`, `sortie/airframe.gd` | `fleet`, `new_jets`, `parts` |
| Тяга, крен, посадка, вертолёты | `flight/player.gd`, `physics/dynamics.gd`, `fleet/controls/rotor.gd`, `physics/suspension.gd`, `planes/tyres.gd` | `physics`, `ground`, `flight`, `rotor_flight`, `dynamics`, `tyres`, `physics_stress.gd` |
| Сенсорное управление и камера | `flight/hud.gd`, `flight/controls.gd`, `flight/layout_editor.gd`, `main.gd`, `next/mobile.gd` | `fire_drag`, `view_gesture`, `controls`, `layout`, `flight_panel` |
| Приборы, карта и мини-радар | `cockpit/`, `flight/chart.gd`, `flight/air_plot.gd`, `systems/minimap.gd`, `flight/contact_labels.gd` | `avionics`, `minimap`, `map_input`, `contact` |
| Трафик и боты | `flight/traffic.gd`, `systems/rival_play.gd`, `systems/match_rules.gd`, `traffic/` | `traffic`, `bots`, `rivals` |
| Падение, пожар и наблюдение | `flight/airframe_fall.gd`, `flight/traffic.gd`, `systems/air_effects.gd`, `flight/observer.gd` | `observer`, `air_effects`, `round` |
| Оружие, боезапас, захват и повреждения | `systems/pulse.gd`, `systems/stock.gd`, `systems/focus.gd`, `flight/comet.gd`, `sortie/live.gd`, `sortie/systems.gd` | `stock`, `pulse`, `focus`, `comet`, `systems` |
| Воздушные подвески, селектор и залпы | `systems/air_stores.gd`, `sortie/plan.gd`, `sortie/rack_picker.gd`, `flight/score_clip.gd`, `fleet/controls/comet_view.gd` | `air_stores`, `comet`, `focus` |
| Модели подвесок | `flight/comet.gd`, `flight/store_batch.gd`, `flight/stores/`, `verification/rack_bake.gd`, `verification/rack_art.gd` | `store_art`, `round` |
| Сход с подвески и след | `flight/wing_display.gd`, `flight/sparks.gd`, `flight/exhaust.gd`, `flight/exhaust.gdshader`, `flight/ember.gdshader` | `wing`, `air_stores` и визуальный полёт |
| Четыре базы в «Воздушном превосходстве» | `sortie/sector.gd`, `sortie/live.gd`, `systems/arena.gd`, `sortie/chart.gd` | `mixed`, `arena`, `round` |
| Сопровождение целей, рельеф, тепловые ловушки | `sortie/awareness.gd`, `systems/focus.gd`, `flight/cinders.gd`, `flight/burst_mesh.gd` | `sensors`, `decoy_motion`, `focus` |
| Прочность крыла, отрыв деталей, асимметрия | `sortie/spars.gd`, `sortie/sections.gd`, `sortie/systems.gd` | `structure`, `asymmetric_load`, `systems` |
| Настройки реализма и управление системами | `sortie/plan.gd`, `sortie/human.gd`, `sortie/checklist.gd`, `lobby/handbook.gd` | `realism`, `checklist`, `handbook` |
| Ведомый, посадка, катапультирование | `sortie/support.gd`, `sortie/rescue.gd`, `sortie/escape.gd` | `rescue`, `escape` |
| Разбор, тренировка и журнал борта | `sortie/black_box.gd`, `sortie/debrief.gd`, `sortie/second_chance.gd`, `sortie/service_history.gd` | `debrief`, `recovery`, `service_history` |
| Эффекты в медиатеке | `flight/replay.gd`, `flight/recorded_tracks.gd`, `flight/replay_effects.gd`, `sortie/field_record.gd`, `traffic/library.gd` | `replay`, `countermeasure_replay` |
| Район 20 баз, эффекты и обслуживание | `systems/arena.gd`, `systems/compound.gd`, `sortie/frontier.gd`, `airfield/turnaround.gd`, `airfield/ground_drive.gd` | `arena`, `blast`, `turnaround`, `ground_drive` |
| Пять регионов, рельеф и лес | `maps/registry.gd`, `maps/regions.gd`, `terrain/terrain.gd`, `forest/`, `weather/` | `maps`, `relief`, `airport_forest`, `scenery` |
| Школа и демонстрации | `physics/academy.gd`, `physics/syllabus.gd`, `physics/instruction.gd`, `physics/instructor.gd`, `physics/example.gd`, `physics/examples/` | `school`, `instructor`, `aerobatics` |
| Задания, сопровождение и маршруты | `missions/catalog.gd`, `missions/director.gd`, `missions/airbridge/`, `flight/navigation.gd` | `missions`, `airbridge`, `navigation` |
| Звук двигателя, переговоры, «Рита» | `sound/audio.gd`, `sound/radio.gd`, `sound/rita.gd`, `sound/rita_bank.gd`, `sound/rita/` | `audio_loop`, `radio`, `mixer`, `rita`, `rita_fleet`, `rita_budget` |
| Карьера, магазин и статистика | `career/profiles.gd`, `career/pilot.gd`, `fleet/shop.gd`, `flight/records.gd`, `main.gd` | `update`, `career`, `fleet_upgrade`, `promo`, `records` |
| Производительность и температура | `flight/graphics.gd`, `systems/governor.gd`, `systems/air_effects.gd` | `governor`, `mobile_limits`, `air_effects` |

## Профили и единицы измерения

- В Godot одна единица длины равна метру. Вперёд относительно модели направлена ось −Z, вверх +Y, вправо +X. Скорость симуляции измеряется в м/с, в интерфейсе по умолчанию показываются км/ч. Поля каталога с суффиксом `_KMH` уже заданы в км/ч.
- В [fleet/catalog.gd](../fleet/catalog.gd) индекс модели сохраняется как ID. `kind` обозначает один из трёх исходных профилей управления. Выбранную модель определяет `vehicle_id()`. При расширении каталога проверяйте параллельные таблицы и учебные записи.
- [career/profiles.gd](../career/profiles.gd) выбирает один из трёх локальных профилей через `user://pilot.slot`. Для первого профиля файлы находятся в `user://`, для двух остальных — в `user://pilots/1/` и `user://pilots/2/`. Основной файл — `pilot.cfg`, резервный — `pilot.prev.cfg`. Перенос выполняется через `pilot-transfer.pzpilot`.
- В `main.gd` список `FIELDS` относится к секции `pilot`. Отдельно записываются статистика, настройки `tablet/preferences` и `sortie/profile`. При добавлении полей задавайте безопасные значения по умолчанию и проверяйте профиль предыдущей версии.

В 1.6.5 поле `round_id` хранится в наборе каждого борта. Сотни задают семейство, младшие две цифры задают номер от единицы. Сохраняйте порядок вариантов в `FAMILIES` и `TIER`. Ноль включает совместимость со старым `seek`, включая чередование. Значение проверяется для выбранной техники. В полёте каждый пуск сохраняет собственный вариант и поколение цели. В профиле флаг `flight_scales` отмечает однократное обновление стандартного комплекта приборов.

## Вылет и повтор

В коротком смешанном бою `sector` хранит свои четыре пункта и 16 машин. После выхода в меню урон и очки этого боя сбрасываются. Прогресс большой кампании на 20 баз лежит отдельно. Обе системы используют одни и те же модели, материалы и анимацию разрушения.

Кольцевой буфер повтора хранит до 45 секунд с частотой 15 отсчётов в секунду. В PZREC2 одна строка по-прежнему содержит 22 поля. Дополнительные каналы `fx` и маски `parts` необязательны. При обрезке начало клипа получает уже активные эффекты. Старые записи открываются без них. Прежде чем добавлять канал, проверьте предел в 3 МиБ на запись, валидацию и первую секунду отрезка, вырезанного из середины манёвра.

Для визуальной проверки задайте `PREVIEW_TEST_OUTPUT` с путём до существующего пустого каталога и завершающим `/`. Запустите `verification/countermeasure_replay_test.gd` с графикой. Тест сохранит кадры выпуска ЛТЦ, пуска ракеты и разрушенной базы. В графическом режиме он также сравнивает вершины следа до и после перемотки.

## Воспроизводимые проверки

На Linux после импорта можно выполнить выборочные тесты в отдельных каталогах.

```bash
set -e
for test in mixed sensors structure rescue countermeasure_replay service_history update; do
    XDG_DATA_HOME="$(mktemp -d)" godot --headless --script "res://verification/${test}_test.gd"
done
```

Полный прогон — `bash verification/check.sh`. В версии 1.7.1 это 113 файлов `*_test.gd` и дополнительный `physics_stress.gd`. Для сравнения приложены [результаты исходной версии](../reports/1.6.4/suite.log). Отдельно проверяйте визуальные изменения, сенсорный ввод, звук и нагрев на телефоне. Частота 60 Гц в физике сама по себе не подтверждает 60 FPS.

### Что проверить вручную

1. Открыть ангар, сменить борт и вернуться в меню. Кнопка «В бой» должна позволить выбрать режим и карту.
2. В учебном полёте выполнить два свайпа обзора. После второго камера сохраняет угол 20 секунд без новых касаний и плавно возвращается, если выбран автоматический возврат. Двойное касание центрирует камеру, когда этот жест включён.
3. В микшере отключить «Риту» и убедиться, что переговоры остаются доступны. Включить её повторно. [События для 45 звуков](../reports/1.6.4/events.md) и [пример экрана](../reports/1.6.4/mixer-on.png).
4. Посмотреть учебный пример, завершить попытку и заново открыть профиль. Проверить XP, G, покупки, звёзды и раскладку управления.
5. Сравнить производительность на одном маршруте при одинаковой графике. Указать устройство, выбранный лимит и длительность проверки.

## Android и материалы

Для сборки следуйте [разделу README](../README.md#сборка-и-проверка-android). Базовый пакет `com.pozyvnoy.valley`, версия 1.7.1, код 28, ABI `arm64-v8a`. Подготовка шаблона, адресов провайдеров, выравнивание и подпись идут отдельными шагами. Подписывать обновление нужно прежним ключом владельца. Тестовые APK и ключи в ветку не входят.

Публичный исходный код не меняет лицензии сторонних материалов. См. [самолёты](../planes/CREDITS.txt), [вертолёты](../fleet/rotors/CREDITS.txt), [рельеф](../planes/TERRAIN.txt), [звук](../sound/SOURCES.txt), [шрифты и значки](../fonts/) и [источники в README](../README.md#источники). Отчёты в `reports/` описывают соответствующие версии игры.
