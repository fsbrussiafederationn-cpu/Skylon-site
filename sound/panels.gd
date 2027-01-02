extends Node3D
## Two local sound sources. Their position follows the damaged surface;
## the listener is still the actual cockpit / chase camera.
const Fleet=preload("res://fleet/catalog.gd")
var g
var whistle:AudioStreamPlayer3D
var flutter:AudioStreamPlayer3D
var _next:=0.
var _time:=0.
var _bias:=0.
var _arm:=1.
var _running:=false
var gain:=0.
var rattle:=0.

func setup(game):
    g=game
    name="DamagedSkin"
    _arm=Fleet.SPAN[g.vehicle_id()]*.33
    if g.player.is_rotor():_arm=2.3
    whistle=_source(g.sound.TRACKS.wind,1)
    flutter=_source(g.sound.TRACKS.screw,2)

func _source(stream:AudioStream,bus_index:int)->AudioStreamPlayer3D:
    var player:=AudioStreamPlayer3D.new()
    player.stream=stream
    player.unit_size=8.
    player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
    player.panning_strength=1.64
    player.max_distance=100.
    player.max_db=-13.
    player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
    player.bus=g.sound._buses[bus_index]
    player.volume_db=-60.
    add_child(player)
    return player

func stop():
    if not _running:return
    _running=false
    whistle.stop()
    flutter.stop()
    gain=0.
    rattle=0.
    _bias=0.
    _next=0.

func _level(src:AudioStreamPlayer3D,level:float,tone:float):
    if level<.002:
        if src.playing:src.stop()
        return
    src.volume_db=linear_to_db(level)
    src.pitch_scale=tone
    if not src.playing:src.play()

func mix(dt:float):
    if g.paused or g.phase!="flight" or not g.player.airborne or g.live_preview:
        stop()
        return
    _next-=dt
    if _next>0.:return
    _next=.04
    var shell=g.sortie.live.health.spar
    var info=g.condition.integrity
    var left:float=1.-info[1]*.01+shell.wear[4]*.004
    var right:float=1.-info[2]*.01+shell.wear[5]*.004
    var worn:=clampf(maxf(left,right)*1.17+(1.-info[3]*.01)*.35,0.,1.)
    if worn<.02:
        stop()
        return
    _running=true
    _time+=_next
    _bias=lerpf(_bias,clampf((right-left)*6.,-1.,1.),.27)
    var rel:float=(g.player.position-g.camera.position).length()
    var external:=smoothstep(7.,38.,rel)
    var strength:=smoothstep(12.,2.85*g.player.takeoff_speed,g.player.speed)
    var strain:=smoothstep(.5,5.,absf(g.sortie.live.crew.load_g-1.))
    var pulse:=.59+.24*sin(_time*23.4)+.17*sin(_time*31.7)
    var exposure:float=(.65+external*.8)*worn*strength
    gain=lerpf(gain,exposure*.24,.24)
    rattle=lerpf(rattle,exposure*pulse*(.063+strain*.31),.48)
    whistle.position=Vector3(_bias*_arm,2.38,1.7)
    flutter.position=Vector3(_bias*_arm*.86,2.22,2.74)
    _level(whistle,gain,1.33+strength*.8+strain*.17)
    _level(flutter,rattle,.56+strength*.61+strain*.37+pulse*.11)
