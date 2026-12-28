# Ресурсы версии 0.11

| Содержимое | Каталог или файл | Источник и условия |
|---|---|---|
| Обычный FPV, модель и карты материалов | [fpv.glb](../assets/models/drones/fpv.glb) | «FPV drone», NOOB, CC BY 4.0. [Источник и изменения](../licenses/FPV_NOTICE.txt) |
| КВН, модель и материалы | [kvn.glb](../assets/models/drones/kvn.glb) | Модель создана по фотографии для этого проекта. [Исходник Blender](../extras/blender/kvn.blend) |
| Приборы Vampire | [Отрисовка в Godot](../vampire_osd.gd) | Компоновка по [фотографии пульта в Focus](https://focus.ua/static/storage/originals/1/1b/c71fa41bbee5a45ed5ac816c5194b1b1.jpg). Подписи и значения в игре описаны в [обзоре 0.11](UPDATE-011.md). |
| Гексакоптер Vampire | [Оригинал от Karosio](../assets/models/air/source/vampire_babayaga.glb) и [адаптация](../assets/models/air/vampire.glb) | 16 254 треугольника, шесть винтов, четыре подвески. [CC BY-NC-SA 4.0, только для некоммерческого использования](../licenses/Airframes.txt) |
| Новые предметы лагеря, руины, пни и бурелом | [assets/front](../assets/front/) | Семь моделей Poly Haven и снимок кирпичной кладки под CC0. [Источники и изменения](../licenses/Front.txt) |
| Миномёт и опоры КВН | [mortar.gd](../mortar.gd), [main.gd](../main.gd) | Авторские игровые 3D-модели на основе [gear_model.gd](../gear_model.gd) |
| Квадроцикл, две версии сетки | [Модели транспорта](../assets/models/vehicles/) | Вспомогательные модели проекта. [Исходник Blender](../extras/blender/atv.blend). Исключены из APK в пресете Android |
| Лес, панорама и покрытие | [Текстуры и шейдеры](../assets/pad/) | Панорама Alps Field, асфальт, трава, лесная почва, камень и кора от Poly Haven под CC0. [Источники](../licenses/Pad.txt). Листва хранится отдельно в foliage.png |
| Персонаж, предметы и постройки | [hands.gd](../hands.gd), [gear_model.gd](../gear_model.gd), [operator.gd](../operator.gd), [camp.gd](../camp.gd), [village.gd](../village.gd) | Геометрия создаётся игровыми скриптами. Для предметов пешего режима скачивание со Sketchfab не требуется |
| Аудио | [WAV и OGG](../assets/audio/) | 28 файлов из 17 записей CC0. [Источники, обработка и наличие моторов](../licenses/Audio.txt) |
| Шрифты | [TTF](../assets/fonts/) | [Noto Sans Display](../licenses/Noto.txt) и [Liberation Serif](../licenses/Liberation.txt). Растровые символы индикаторов отрисовывает osd.gd |
| Движок | Godot 4.7.2 | [Условия использования](../licenses/Godot.txt) |

## Как менять ресурсы

Две редактируемые сцены в [extras/blender](../extras/blender/) содержат упакованные текстуры. При изменении модели экспортируй её в GLB и проверь масштаб, имена узлов и материалы в Godot. К файлам в каталоге assets прилагаются настройки импорта. Сохраняй рядом с исходниками файлы .import и .uid.

## Материалы и рельеф версии 0.9

Для игры достаточно открыть готовый проект. Для изменения основных ресурсов есть дополнительные генераторы в каталоге scripts. Их запускают из корневой папки на компьютере. Команды перезапишут соответствующие ресурсы.

| Файл | Происхождение |
|---|---|
| [valley.res](../assets/pad/valley.res) | Собственная карта высот. [Генератор](../scripts/bake_relief.py) использует NumPy, SciPy и [скрипт сохранения для Godot](../scripts/save_relief.gd). |
| [woodland.png](../assets/pad/woodland.png) | Собственный атлас сосны, берёзы, листвы и папоротника. [Исходный код](../scripts/bake_woodland.cpp) для C++17. |
| [thread.png](../assets/pad/thread.png) | Процедурные каналы рисунка ткани и зерна. [Генератор](../scripts/bake_thread.py) использует NumPy, SciPy и Pillow. |
| [forest_ground_04](https://polyhaven.com/a/forest_ground_04), [rocky_terrain_02](https://polyhaven.com/a/rocky_terrain_02), [rocky_terrain_03](https://polyhaven.com/a/rocky_terrain_03), [bark_brown_02](https://polyhaven.com/a/bark_brown_02) | Четыре диффузные карты Poly Haven, 1024 × 1024, лицензия CC0. |

```bash
python3 scripts/bake_relief.py
python3 scripts/bake_thread.py
out=$(mktemp -d)
g++ -std=c++17 -O3 -o "$out/woodland" scripts/bake_woodland.cpp
"$out/woodland" | convert -size 3072x3072 -depth 8 rgba:- -resize 1024x1024 -strip PNG32:assets/pad/woodland.png
godot --headless --import
```

[Ролик версии 0.9](../extras/Gameplay-0.9.mp4) и [снимки](screens/) сделаны в Godot на компьютере. В сцене лечения задано ранение для демонстрации анимации. Пейзажи сняты обзорной камерой. [Сравнение версий 0.8 и 0.9](RELIEF.md).
