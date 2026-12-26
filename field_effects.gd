extends Node3D
## Эффекты пешего режима не используют камеру повтора.
var player
var game
var live:=false
var _grenade:Node3D
var _velocity:=Vector3.ZERO
var _age:=0.
var _blast:=preload("res://blast.gd").new()
var _smoke:=0.
var _hit:=MeshInstance3D.new()
var _spark:=0.
var _audio:={}
var _rng:=RandomNumberGenerator.new()

func setup(p):
 player=p
 game=p.game
 add_child(_blast)
 _grenade=load("res://gear_model.gd").grenade()
 add_child(_grenade)
 var sphere:=SphereMesh.new()
 sphere.radius=.046
 sphere.height=.092
 sphere.radial_segments=6
 sphere.rings=3
 var mat:=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.albedo_color=Color("ffd582")
 sphere.material=mat
 _hit.mesh=sphere
 add_child(_hit)
 for k in ["shot","cloth","click","step","boom"]:
  var speaker:=AudioStreamPlayer.new()
  speaker.max_polyphony=4
  match k:
   "boom":speaker.stream=game.OUTDOOR_HIT
   "shot":speaker.stream=game.scouts._snap()
   _:speaker.stream=_sample(k)
  _audio[k]=speaker
  add_child(speaker)
 clear()

func _sample(key:String)->AudioStreamWAV:
 var length:=int(22050*(.34 if key=="cloth" else .18))
 var wav:=AudioStreamWAV.new()
 wav.mix_rate=22050
 wav.format=AudioStreamWAV.FORMAT_16_BITS
 var data:=PackedByteArray()
 data.resize(length*2)
 var low:=0.
 for i in length:
  var n:=_rng.randf_range(-1.,1.)
  low=lerpf(low,n,.125)
  var t:=i/22050.
  var x:=0.
  match key:
   "cloth":x=(low*.54+n*.068)*pow(sin(PI*i/length),2.)*(.6+.34*sin(t*53.))
   "step":x=(low*.94+.22*sin(t*(640.-t*1250.)))*exp(-23.*t)+n*.06*exp(-32.*absf(t-.06))
   "click":x=(n*.46+sin(t*4422.)*.26)*exp(-88.*t)+(.28*n+.21*sin(t*6807.))*exp(-145.*absf(t-.069))
  data.encode_s16(i*2,roundi(clampf(x,-1.,1.)*31000))
 wav.data=data
 return wav

func sound(key:String,strength:float):
 if game.settings.volume<.001:return
 var s:AudioStreamPlayer=_audio[key]
 s.volume_linear=game.settings.volume*strength
 s.pitch_scale=_rng.randf_range(.91,1.08)*(.72 if key=="shot" else 1.)
 s.play()

func clear():
 live=false
 _grenade.hide()
 _hit.hide()
 _blast.clear()
 _smoke=0.
 _spark=0.
 for s in _audio.values():s.stop()

func shot(origin:Vector3,dir:Vector3):
 sound("shot",.93)
 var nearest:=135.
 var id:=-1
 var npc=game.scouts
 for i in npc.total:
  if npc.down[i]:continue
  var a=npc.actors[i]
  var bounds:=AABB(a.position+Vector3(-.34,0,-.34),Vector3(.68,a.pivot.position.y+.85,.68))
  var pt=bounds.intersects_ray(origin,dir)
  if pt!=null and origin.distance_to(pt)<nearest:
   nearest=origin.distance_to(pt)
   id=i
 for j in range(1,ceili(nearest/.105)+1):
  var at:=origin+dir*minf(nearest,j*.105)
  if at.y<game.course.ground_y(at)+.03 or player.blocked(at):
   _hit.position=at-dir*.04
   _hit.show()
   _spark=.073
   return
 if id>=0:
  npc.defeat(id,origin)
  player.hitmark=1.
  player.notify("Поражено  %d / %d"%[npc.eliminated,npc.total],1.1)

func toss(origin:Vector3,dir:Vector3):
 _grenade.position=origin
 _grenade.rotation=Vector3.ZERO
 _grenade.reset_physics_interpolation()
 _grenade.show()
 _velocity=dir*14.+Vector3.UP*3.1
 live=true
 _age=0.
 sound("cloth",.7)

func _fly(dt:float):
 _age+=dt
 _velocity.y-=12.*dt
 for axis in [0,1,2]:
  var to:=_grenade.position
  to[axis]+=_velocity[axis]*dt
  if to.y<game.course.ground_y(to)+.068 or player.blocked(to):
   if absf(_velocity[axis])>1.3:sound("click",.28)
   _velocity[axis]*=-.36
   if axis==1:_velocity*=Vector3(.76,1.,.76)
  else:_grenade.position=to
 if _grenade.position.y<game.course.ground_y(_grenade.position)+.09:
  _velocity=_velocity.move_toward(Vector3.ZERO,dt*11.)
 _grenade.rotation.x+=dt*minf(8.,_velocity.length()*.79)
 if _age<2.1:return
 live=false
 _grenade.hide()
 var at:=_grenade.position
 _blast.play(at,1,true)
 _smoke=2.3
 sound("boom",.76)
 var npc=game.scouts
 var hit:int=npc.blast_at(at)
 if hit>0:
  player.hitmark=1.
  player.notify("Поражено  +%d"%hit)
 var gap:=at.distance_to(player.position+Vector3.UP)
 if gap<5. and npc._open_span(at,player.position+Vector3.UP):
  player.injure(72.*(1.-gap/5.),true)

func tick(dt:float):
 if live:_fly(dt)
 if _spark>0.:
  _spark-=dt
  _hit.visible=_spark>0.
 if _smoke>0.:
  _smoke-=dt
  _blast.tick(dt)
  if _smoke<=0.:_blast.clear()
