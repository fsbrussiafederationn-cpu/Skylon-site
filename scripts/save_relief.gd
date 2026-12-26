extends SceneTree

func _initialize():
 var samples:=FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])
 var img:=Image.create_from_data(2049,2049,false,Image.FORMAT_RH,samples)
 var error:=ResourceSaver.save(img,"res://assets/pad/valley.res",ResourceSaver.FLAG_COMPRESS)
 quit(error)
