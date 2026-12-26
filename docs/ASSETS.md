# Ресурсы версии 0.7

| Содержимое | Каталог или файл | Источник и условия |
|---|---|---|
| Обычный FPV, модель и карты материалов | [fpv.glb](../assets/models/drones/fpv.glb) | «FPV drone», NOOB, CC BY 4.0. [Источник и изменения](../licenses/FPV_NOTICE.txt) |
| КВН, модель и материалы | [kvn.glb](../assets/models/drones/kvn.glb) | Модель создана по фотографии для этого проекта. [Исходник Blender](../extras/blender/kvn.blend) |
| Квадроцикл, две версии сетки | [Модели транспорта](../assets/models/vehicles/) | Вспомогательные модели проекта. [Исходник Blender](../extras/blender/atv.blend). Исключены из APK в пресете Android |
| Лес, панорама и покрытие | [Текстуры и шейдеры](../assets/pad/) | Панорама Alps Field, асфальт и трава от Poly Haven под CC0. [Источники](../licenses/Pad.txt). Листва хранится отдельно в foliage.png |
| Персонаж, предметы и постройки | [hands.gd](../hands.gd), [gear_model.gd](../gear_model.gd), [operator.gd](../operator.gd), [camp.gd](../camp.gd), [village.gd](../village.gd) | Геометрия создаётся игровыми скриптами. Для предметов пешего режима скачивание со Sketchfab не требуется |
| Аудио | [WAV и OGG](../assets/audio/) | Запись qubodup, CC0, и эффекты Sound. [Обработка и авторство](../licenses/Audio.txt). Часть звуков создаётся в коде |
| Шрифты | [TTF](../assets/fonts/) | [Noto Sans Display](../licenses/Noto.txt) и [Liberation Serif](../licenses/Liberation.txt). Растровые символы индикаторов отрисовывает osd.gd |
| Движок | Godot 4.7.2 | [Условия использования](../licenses/Godot.txt) |

## Как менять ресурсы

Две редактируемые сцены в [extras/blender](../extras/blender/) содержат упакованные текстуры. При изменении модели экспортируй её в GLB и проверь масштаб, имена узлов и материалы в Godot. К файлам в каталоге assets прилагаются настройки импорта. Сохраняй рядом с исходниками файлы .import и .uid.

В [extras/Gameplay.mp4](../extras/Gameplay.mp4) показана тестовая запись из Godot. Для демонстрации аптечки задано ранение, переход в лагерь сокращён. Изображения в [screens](screens/) сделаны на компьютере, часть кадров взята из предыдущей версии для показа сохранившихся режимов.
