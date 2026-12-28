extends Node3D
## Vampire UAV (BabaYaga), Karosio. См. res://licenses/Airframes.txt.
## Размах в нейтральной позе равен 1, верх +Y, камера смотрит по -Z.
const VAMPIRE := preload("res://assets/models/air/vampire.glb")
const ROTOR_NAMES := [&"Prop_FL", &"Prop_FR", &"Prop_RL", &"Prop_RR", &"Prop_ML", &"Prop_MR"]
const DIRECTION := [1., -1., 1., -1., -1., 1.]

var _slots: Array[Node3D] = []
var _rotors: Array[Node3D] = []

func _ready() -> void:
 set_process(false)

func setup(profile_id: int) -> void:
 if profile_id != 2:
  push_error("Этот профиль не содержит модели Vampire.")
  return
 if not _rotors.is_empty():
  return
 var aircraft:=VAMPIRE.instantiate() as Node3D
 add_child(aircraft)
 for rotor_name in ROTOR_NAMES:
  _rotors.append(aircraft.find_child(rotor_name, true, false) as Node3D)
 for i in range(1,5):
  _slots.append(aircraft.find_child("Slot%d" % i, true, false) as Node3D)

func loadout(amount: int, round_item: bool) -> void:
 # У исходной модели четыре отдельных подвески. Отдельного диска у автора нет.
 for i in _slots.size():
  _slots[i].visible = not round_item and i < amount

func spin(active: bool) -> void:
 set_process(active and not _rotors.is_empty())
 if not active:
  for rotor in _rotors:
   rotor.rotation = Vector3.ZERO

func _process(delta: float) -> void:
 if not is_visible_in_tree():
  return
 for i in _rotors.size():
  _rotors[i].rotate_y(delta * 38. * DIRECTION[i])
