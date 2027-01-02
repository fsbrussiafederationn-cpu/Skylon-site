extends AudioStreamPlayer
## A short, one-shot exchange, never a bed. The flight owns this player:
## re-entering the menu or changing aircraft cannot revive an old line.
const PILOT=preload("res://sound/audio.gd").Channel.PILOT
const CALLS:={
    "contact":preload("res://sound/atc/contact.ogg"),
    "weather":preload("res://sound/atc/weather.ogg"),
    "visibility":preload("res://sound/atc/visibility.ogg"),
    "level":preload("res://sound/atc/level.ogg"),
    "wind":preload("res://sound/atc/wind.ogg"),
    "fuel":preload("res://sound/atc/fuel.ogg"),
    "position":preload("res://sound/atc/position.ogg"),
    "report":preload("res://sound/atc/report.ogg"),
    "clear":preload("res://sound/atc/clear.ogg"),
}
var rita=preload("res://sound/rita.gd").new()
var squelch:=AudioStreamPlayer.new()
var played:Dictionary={}
var current:=""
var _last_weather:=-1
var _leg:=0.
var _air:=false
var _landed:=false
var _elapsed:=0.
var _fuel:=1.
var _height:=0.
var _rest:=0.

func setup(g):
    add_child(rita)
    rita.setup(g)
    bus=g.sound._buses[PILOT]
    squelch.bus=bus
    squelch.volume_db=-8.
    add_child(squelch)
    finished.connect(_release)
    volume_db=-4.5
    _air=g.player.airborne
    _height=g.player.position.y
    _fuel=g.dynamics.fuel
    _last_weather=g.weather
    if g.escort:_leg=g.escort.metres

func _release():
    if current.is_empty() or rita.busy():return
    squelch.stream=rita.Bank.CLIPS.MessageEnd
    squelch.play()
    current=""

func _cut():
    if playing:stop()
    if squelch.playing:squelch.stop()
    current=""

func _offer(id:String):
    if id in played or playing or _rest>0.:return
    played[id]=true
    current=id
    squelch.stream=rita.Bank.CLIPS.MessageBegin
    squelch.play()
    stream=CALLS[id]
    play()
    _rest=stream.get_length()+1.3

func tick(g,dt:float):
    if g.starting:return
    rita.tick(g,dt)
    var muted:bool=not g.radio_on or g.mix_values[PILOT]<=.0001 or g.volume<=.0001
    if g.get("sortie") and g.sortie.live and not g.sortie.live.support.connected():muted=true
    if g.phase not in ["taxi","runway","flight"] or g.paused or g.live_preview or muted:
        _cut()
        if not (g.paused or g.live_preview):
            _air=g.player.airborne
            _last_weather=g.weather
            _fuel=g.dynamics.fuel
            _height=g.player.position.y
            if g.escort:_leg=g.escort.metres
        return
    _rest=maxf(0.,_rest-dt)
    _elapsed+=dt
    if not playing:current=""
    var p=g.player
    var air:bool=p.airborne
    var fuel:float=g.dynamics.fuel
    var low:bool=air and (p.stalled or (g.altitude<100. and p.velocity.y< -5.))
    var urgent:bool=rita.busy() or low or g.warning>0. or fuel<=.08 or p.crashed
    var escort=g.escort
    if urgent:
        _cut()
    elif fuel<=.30 and _fuel>.30 and air:
        _offer("fuel")
    elif not air:
        if _air:_landed=true
        if _landed and p.speed<14.:_offer("clear")
        elif not _landed and _elapsed>1.5 and p.speed<34.:
            if g.weather in [0,1,2]:_offer("weather")
            elif g.weather in [4,5,6,7,8]:_offer("visibility")
    elif escort:
        # The route actually passes the distances and heights heard on air.
        if _leg<146000. and escort.metres>=146000.:_offer("position")
        elif _height<4950. and p.position.y>=4950.:_offer("wind")
        elif _leg<495000. and escort.metres>=495000.:_offer("clear")
        elif _elapsed>1. and escort.metres<3000.:_offer("contact")
        elif escort.metres>3800. and escort.metres<9000. and p.position.y<3670.:_offer("level")
    elif g.altitude>120. and g.clock<28. and g.clock>3. and not _landed:
        _offer("contact")
    if air and not urgent and g.weather!=_last_weather and g.weather in [4,5,6,7,8]:
        _offer("report")
    _last_weather=g.weather
    _fuel=fuel
    _air=air
    _height=p.position.y
    if escort:_leg=escort.metres
