extends SceneTree
# Для воспроизводимости используй чистый каталог user:// и --fixed-fps 30.
# Последний аргумент после -- задаёт каталог для снимков.
var game
var target: String

func _initialize():
 var args := OS.get_cmdline_user_args()
 if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):
  printerr("Передай после -- полный путь к каталогу для снимков")
  quit(1)
  return
 target=args[0]
 call_deferred("_capture")

func _measure(scene: String):
 for frame in 4:
  await process_frame
 await RenderingServer.frame_post_draw
 var calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
 var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
 print("%s   %d calls   %d primitives" % [scene, calls, primitives])
 var path := target.path_join(scene+".jpg")
 if root.get_texture().get_image().save_jpg(path,.97)!=OK:
  printerr("Не удалось сохранить ", path)
  quit(1)

func _capture():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 await _measure("intro")
 game.begin_foot()
 await _measure("foot")
 game.intro()
 game.begin(game.SEARCH)
 await _measure("search")
 game.intro()
 await _measure("after")
 # Дай движку завершить затухание звука после возврата в меню.
 for frame in 44:
  await process_frame
 OS.delay_msec(300)
 quit()
