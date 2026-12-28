extends RefCounted
## Имена профилей стабильны при миграции из 0.9. Недоступные страницы
## нельзя превратить в заглушку редактированием пользовательского конфига.
const NAMES:=["FPV 40″","КВН","Vampire","Matrice 4T","ROI"]
const SECTIONS:=["pilot","kvn","vampire","matrice","roi"]
const HEAVY:=2

func available(id:int)->bool:
 return id in [0,1] or (id==HEAVY and ResourceLoader.exists("res://new_aircraft.gd"))

func append_models(root:Node3D,models:Array[Node3D]):
 if not available(HEAVY):return
 var frame:Node3D=load("res://new_aircraft.gd").new()
 root.add_child(frame)
 frame.call("setup",HEAVY)
 models.append(frame)
