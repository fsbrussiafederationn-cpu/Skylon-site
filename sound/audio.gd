extends Node
## Original lobby score, processed field recordings and arcade cues (SOURCES.txt).
## All levels below are linear gain. The game's Master bus handles user volume.
enum Channel { ENGINE, WIND, MECHANICS, TRAFFIC, PILOT, EFFECTS, UI, MUSIC }
const LABELS := ["Двигатель", "Ветер", "Механика", "Другие борта", "Сигналы", "Эффекты", "Интерфейс", "Музыка"]
# Per-sortie vehicle key. The three legacy slots still select the base mixer.
var airframe:=-1
func is_rotor()->bool:
    return airframe in [3,4]

const TRACKS := {
    "rotor3": preload("res://scenery/velocity/rotor3.ogg"),
    "rotor4": preload("res://scenery/velocity/rotor4.ogg"),
    "hangar": preload("res://sound/hangar.ogg"),
    "motor0": preload("res://sound/motor0.ogg"),
    "motor1": preload("res://sound/motor1.ogg"),
    "motor2": preload("res://sound/motor2.ogg"),
    "roar": preload("res://sound/roar.ogg"),
    "wheels": preload("res://sound/wheels.ogg"),
    "wind": preload("res://sound/wind.ogg"),
    "buffet": preload("res://sound/buffet.tres"),
    "rush": preload("res://sound/rush.tres"),
    "pump": preload("res://sound/pump.tres"),
    "screw": preload("res://sound/screw.tres"),
    "friction": preload("res://sound/friction.tres"),
}
const Bank=preload("res://sound/field.gd")
const BLASTS := [Bank.CLIPS.blast, Bank.CLIPS.blast_b, Bank.CLIPS.blast_c]
var _blast_index:=0
const FX := {
    "click":[Bank.CLIPS.key_click,.155],
    "select":[Bank.CLIPS.key_select,.218],
    "back":[Bank.CLIPS.key_back,.148],
    "confirm":[Bank.CLIPS.key_confirm,.192],
    "on":[Bank.CLIPS.key_on,.168],
    "off":[Bank.CLIPS.key_off,.168],
    "start":[Bank.CLIPS.key_start,.236],
    "blast":[Bank.CLIPS.blast,.66],
    "release":[Bank.CLIPS.release,.28],
    "cover0":[Bank.CLIPS.cover0,.22],
    "cover1":[Bank.CLIPS.cover1,.23],
    "cover2":[Bank.CLIPS.cover2,.18],
    "liftoff": [preload("res://sound/liftoff.ogg"), .30],
    "launch": [preload("res://sound/launch.ogg"), .46],
    "flare": [preload("res://sound/flare.ogg"), .41],
    "warning": [preload("res://sound/warning.ogg"), .40],
    "hit": [preload("res://sound/hit.ogg"), .48],
    "crash": [preload("res://sound/crash.ogg"), .61],
    "score": [preload("res://sound/score.ogg"), .38],
    "latch": [preload("res://sound/latch.tres"), .26],
    "seam": [preload("res://sound/seam.tres"), .12],
    "contact": [preload("res://sound/contact.tres"), .43],
    "stall": [preload("res://sound/stall.tres"), .14],
    "settle": [preload("res://sound/settle.tres"), .09],
    "chime": [preload("res://sound/chime.tres"), .17],
}
const MOTORS := ["motor0", "motor1", "motor2"]
const IDLE := [.72, .79, .64]
const PITCH_RANGE := [.46, .52, .77]
const HOWL = preload("res://sound/howl.ogg")
var _howl:AudioStreamPlayer
var _howl_delay := 0.
var _sample:AudioStreamPlayer
var _sample_age:=0.
var _sample_loop:=false
var _sample_gain:=0.
var _preview_kind:=0
var _layers: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _spool := 0.0
var _speed := 0.0
var _master_duck := 1.0
# Neutral values preserve the standalone mixer. Updated once per frame by
# Soundscape. These are source gains; user bus levels remain independent.
var motor_gain := 1.
var motor_ratio := 1.
var air_gain := 1.
var music_gain := 1.
var canopy:=0.
var _delay:AudioEffectDelay
var _compressors:Dictionary={}
var night:=false
var _test:AudioStreamPlayer
var mechanical_gain := 1.
var _warn_cooldown := 0.

func _add_player(label: String) -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    player.name = label
    add_child(player)
    return player

# Real buses affect even the tails of currently playing effects. The main
# volume remains the independent master, including the zero-volume option.
var _buses:Array[StringName] = []
var _mix:Array = [1.,1.,1.,1.,1.,1.,1.,1.]

func _channel(key:String) -> int:
    match key:
        "motor0","motor1","motor2","roar","howl","rotor3","rotor4": return Channel.ENGINE
        "wind","buffet","rush": return Channel.WIND
        "wheels","pump","screw","latch","seam","contact","friction","cover0","cover1","cover2": return Channel.MECHANICS
        "warning","liftoff","score","stall","settle","chime": return Channel.PILOT
        "blast","release","crash","hit","launch","flare": return Channel.EFFECTS
        "click","select","start","back","confirm","on","off": return Channel.UI
        "hangar": return Channel.MUSIC
    return Channel.EFFECTS

func apply_mix(values:Array) -> void:
    for i in LABELS.size():
        var v = values[i] if i<values.size() else 1.
        var value := float(v) if (v is int or v is float) and is_finite(float(v)) else 1.
        # Ten successive menu decrements may leave a 1e-16 remainder.
        _mix[i]=0. if is_zero_approx(value) else clampf(value,0.,1.)
        if i>=_buses.size(): continue
        var n:=AudioServer.get_bus_index(_buses[i])
        if n<0: continue
        AudioServer.set_bus_volume_db(n,linear_to_db(maxf(.0001,_mix[i])))
        AudioServer.set_bus_mute(n,_mix[i]==0.)

func _ready() -> void:
    for i in LABELS.size():
        var index:=AudioServer.bus_count
        var bus:=StringName("Flight_%d_%d" % [get_instance_id(),i])
        AudioServer.add_bus()
        AudioServer.set_bus_name(index,bus)
        _buses.append(bus)
    apply_mix(_mix)
    for key in TRACKS:
        var p := _add_player(key)
        p.bus = _buses[_channel(key)]
        var loop:AudioStream = TRACKS[key]
        if loop is AudioStreamOggVorbis: loop.loop = true
        p.stream = loop
        p.volume_db = -72.
        _layers[key] = p
    _test=_add_player("ChannelCheck")
    _test.bus=_buses[Channel.UI]
    _test.volume_linear=.235
    _sample=_add_player("Preview")
    _howl=_add_player("Surge")
    _howl.bus=_buses[Channel.ENGINE]
    _howl.stream=HOWL
    _howl.volume_db=-72.
    for i in 7:
        _voices.append(_add_player("Effect%d" % i))
    var music: AudioStreamPlayer = _layers["hangar"]
    music.volume_linear = .36
    music.play()

func _layer(key: String, gain: float, pitch: float, weight: float) -> void:
    var p: AudioStreamPlayer = _layers[key]
    if gain < .0005 and not p.playing: return
    if not p.playing:
        p.volume_db = -72.
        p.pitch_scale = pitch
        p.play()
    var level := lerpf(p.volume_linear, gain, weight)
    if level < .0005 and gain < .0005:
        p.stop()
        return
    p.volume_linear = maxf(level, .0001)
    if gain > .001:
        p.pitch_scale = lerpf(p.pitch_scale, pitch, weight)

# Hear just one example when adjusting a quiet channel in the menu.
# Limit to one voice and release immediately on resuming gameplay.
func preview(channel:int) -> void:
    if channel<0 or channel>=LABELS.size() or not is_instance_valid(_sample):return
    _sample.stop()
    if _mix[channel]<=0.:return
    if channel==Channel.MUSIC and _layers.hangar.playing:return
    var items:=[MOTORS[_preview_kind],"wind","latch",MOTORS[(_preview_kind+1)%3],"chime","hit","select","hangar"]
    var key:String=items[channel]
    _sample_gain=[.34,.24,.26,.23,.17,.34,.23,.34][channel]
    _sample_age=0.
    _sample_loop=key in TRACKS
    _sample.bus=_buses[channel]
    _sample.stream=TRACKS[key] if key in TRACKS else FX[key][0]
    _sample.pitch_scale=.92 if channel==Channel.ENGINE else 1.08 if channel==Channel.TRAFFIC else 1.
    _sample.volume_linear=.001 if key in TRACKS else _sample_gain
    _sample.play(.25 if key in TRACKS else 0.)

func mix_state(phase: String, kind: int, throttle: float, speed: float, airborne: bool, delta: float) -> void:
    if _layers.is_empty(): return
    _warn_cooldown = maxf(0.,_warn_cooldown-delta)
    _master_duck = lerpf(_master_duck, 1., 1.-exp(-delta*2.7))
    var k := clampi(kind,0,2)
    var lobby := phase=="menu"
    var running := not lobby and phase!="end"
    _preview_kind=k
    if _sample.playing:
        _sample_age+=delta
        if running or _sample_age>=.68:
            _sample.stop()
        else:
            var release:=1.-smoothstep(.41,.68,_sample_age)
            var attack:=smoothstep(0.,.04,_sample_age) if _sample_loop else 1.
            _sample.volume_linear=maxf(.0001,_sample_gain*attack*release)
    var command := clampf(throttle,0.,1.) if running else 0.
    if phase=="taxi": command=maxf(command,.17)
    var previous_spool := _spool
    _spool = lerpf(_spool,command,1.-exp(-delta*(4.4 if k==2 else 2.45)))
    _speed = lerpf(_speed, absf(speed) if running else 0.,1.-exp(-delta*7.))
    var w := 1.-exp(-delta*5.5)
    var flight_level := _master_duck if running else 0.0
    var prop := k==2
    var rotor:=is_rotor()
    # The characteristic rise appears on acceleration only. It doesn't cycle
    # every few seconds in cruise, and pauses and throttle cuts fade it out.
    _howl_delay=maxf(0.,_howl_delay-delta)
    if not rotor and k==1 and running and previous_spool<.57 and _spool>=.57 and _howl_delay<=0.:
        _howl.volume_db=-72.
        _howl.play()
        _howl_delay=11.
    if _howl.playing:
        var target := .114*flight_level*motor_gain*smoothstep(.35,.76,_spool) if k==1 and not rotor else .0
        var gain := lerpf(_howl.volume_linear,target,1.-exp(-delta*9.))
        _howl.volume_linear=maxf(.00001,gain)
        if target<.001 and gain<.0005: _howl.stop()
    if lobby: _howl_delay=0.
    # Wind used to plateau at 185 m/s for both jets, long before cruise.
    # Give the upper speed range a second, smoother change of register.
    var slip:=smoothstep(5.,77. if prop else 103. if rotor else 220.,_speed)
    var fast:=0. if rotor or prop else .38*smoothstep(105.,365.,_speed)+.62*smoothstep(280.,740.,_speed)
    var prop_tone:=1.
    if airframe in [15,16]:prop_tone=.70 if airframe==15 else .81
    if prop and airframe>=5 and airframe<=10:
        prop_tone=[.84,.94,1.12,1.02,.91,1.08][airframe-5]
    if airframe==11:prop_tone=.91+.047*_spool
    elif airframe==12:prop_tone=1.08-.036*slip
    var wheels := smoothstep(1., 21. if prop else 47., _speed) if not airborne else 0.
    _layer("hangar", (.39 if lobby else .0)*_master_duck*music_gain, 1., 1.-exp(-delta*2.8))
    for i in 3:
        var gain := flight_level * (.19+.26*_spool) if i==k and not rotor else 0.
        _layer(MOTORS[i], gain*motor_gain, (IDLE[i]+PITCH_RANGE[i]*_spool)*motor_ratio*prop_tone, w)
    # Two distinct, seamless rotor beds. Use the existing engine channel
    # so the user's fader, cockpit perspective and pause also affect them.
    var rotor_level:=flight_level*motor_gain*(.225+.22*_spool+.05*slip)
    var rotor_tone:=(.66+.36*smoothstep(0.,.71,_spool)+.06*slip)*motor_ratio
    _layer("rotor3",rotor_level if airframe==3 else 0.,rotor_tone,w)
    _layer("rotor4",rotor_level if airframe==4 else 0.,rotor_tone,w)
    var roar:=0. if rotor else smoothstep(.18,1.,_spool)
    _layer("roar", flight_level*motor_gain*roar*(.052 if prop else .17+.039*fast), (.75+.42*_spool+.072*fast)*(prop_tone if airframe in [11,12] else 1.), w)
    _layer("wind", .037 if lobby else flight_level*air_gain*(.025+slip*.225+fast*.113), .78+slip*.405+fast*.32, w)
    _layer("wheels", flight_level*mechanical_gain*wheels*.28,clampf(.42+_speed*.014,.46,1.61),1.-exp(-delta*12.))

    var motion := 1.-exp(-delta*19.)
    _layer("pump", flight_level*mechanical_gain*_pump*.115, _pump_pitch, motion)
    _layer("screw", flight_level*mechanical_gain*_screw*.072, _screw_pitch, motion)
    _layer("friction", flight_level*mechanical_gain*_braking*.18, .72+.56*wheels, motion)
    _layer("buffet", flight_level*air_gain*_buffet*.21, .85+.33*slip, w)
    _layer("rush", flight_level*air_gain*_rush*(.14+.047*slip+.062*fast), .69+.44*slip+.255*fast, w)

# Physics sets targets, rendering interpolates gain. This avoids frame-rate
# dependent triggers and false touches on an airborne restart or teleport.
var _pilot_id:=0
var _pump:=0.
var _screw:=0.
var _pump_pitch:=1.
var _screw_pitch:=1.
var _braking:=0.
var _buffet:=0.
var _rush:=0.
var _previous_speed:=0.
var _previous_gear:=1.
var _previous_flap:=0.
var _previous_sink:=0.
var _was_airborne:=false
var _was_stalled:=false
var _seam_distance:=0.
var _stall_delay:=0.

func monitor(player,dt:float,altitude:float=-1.) -> void:
    if dt<=0. or player.crashed:return
    var fresh:bool=player.get_instance_id()!=_pilot_id
    if fresh:
        _pilot_id=player.get_instance_id()
        _previous_gear=player.gear
        _previous_flap=player.flap
        _previous_speed=player.speed
        _was_airborne=player.airborne
        _was_stalled=false
        _seam_distance=0.
        _stall_delay=0.
    if is_rotor():
        _pump=0.
        _screw=0.
        _braking=0.
        _buffet=0.
        _rush=(1.-smoothstep(5.,80.,altitude))*smoothstep(12.,73.,player.speed) if player.airborne and altitude>=0. else 0.
        if _was_airborne and not player.airborne:
            cue("contact",.5+.45*smoothstep(.1,6.,_previous_sink),.92)
        _was_airborne=player.airborne
        _previous_sink=-player.velocity.y
        return
    var gear_delta:float=player.gear-_previous_gear
    var flap_delta:float=player.flap-_previous_flap
    _pump=float(not is_zero_approx(gear_delta))
    _screw=float(not is_zero_approx(flap_delta))
    if _pump>0.:
        _pump_pitch=.88 if gear_delta>0. else 1.13
        if player.gear==0. or player.gear==1.:
            cue("latch",1.,_pump_pitch)
    if _screw>0.:_screw_pitch=.91 if flap_delta>0. else 1.18
    _braking=0.
    _buffet=0.
    _rush=0.
    _stall_delay=maxf(0.,_stall_delay-dt)
    if player.airborne:
        _seam_distance=0.
        var forward:float=-player.basis.z.dot(player.velocity.normalized())
        var relative:float=player.speed / maxf(player.takeoff_speed,1.)
        _buffet=(1.-smoothstep(.76,.994,forward))*smoothstep(.15,.80,relative)
        if player.stalled:_buffet=maxf(.83,_buffet)
        if altitude>=0.:
            var fade_distance:float=145. if airframe>=2 and airframe<=10 else lerpf(148.,406.,smoothstep(88.,565.,player.speed))
            _rush=(1.-smoothstep(8.,fade_distance,altitude))*smoothstep(.72,2.4,relative)
        if player.stalled and _stall_delay<=0.:
            cue("stall")
            _stall_delay=4.
        elif not player.stalled and _was_stalled:
            cue("settle")
            _stall_delay=0.
    else:
        if _was_airborne:
            var impact:=smoothstep(.1,8.,_previous_sink)
            cue("contact",.53+impact*.47,1.15-.27*impact)
        elif player.speed>2.:
            _braking=smoothstep(12.,24.,(_previous_speed-player.speed)/dt)*smoothstep(2.,21.,player.speed)
            _seam_distance+=dt*player.speed
            if _seam_distance>=18.:
                _seam_distance=fmod(_seam_distance,18.)
                var roll:=smoothstep(2.,67.,player.speed)
                cue("seam",.23+roll*.77,.76+.48*roll)
    _was_airborne=player.airborne
    _was_stalled=player.stalled
    _previous_sink=-player.velocity.y
    _previous_gear=player.gear
    _previous_flap=player.flap
    _previous_speed=player.speed

func gate(index:int,total:int=12) -> void:
    # Each ring raises the pitch. The final gate lands one octave above start.
    var n:=clampf(float(index-1)/maxi(1,total-1),0.,1.)
    cue("chime",1.,pow(2.,roundf(n*12.)/12.))

func cue(tag: String, strength:=1., pitch:=1.) -> void:
    if not FX.has(tag) or _voices.is_empty(): return
    var channel:=_channel(tag)
    if _mix[channel]<=0.:return
    if tag=="warning":
        if _warn_cooldown > 0.: return
        _warn_cooldown = 1.65
    var clip: Array = FX[tag]
    # All edits use one playback slot. Consecutive simultaneous events
    # coalesce and a later hit replaces the previous tail.
    var impact:bool=tag=="blast"
    var voice: AudioStreamPlayer
    for v in _voices:
        if v.playing and (v.stream==clip[0] or (impact and v.stream in BLASTS)):
            if v.get_playback_position() < .095: return
            voice = v
            break
        if not v.playing: voice = v
    if not voice:
        if not tag in ["crash","score","contact","warning","stall","chime"]: return
        voice = _voices[0]
    if tag=="crash": _master_duck = .17
    elif tag in ["hit","score"]: _master_duck = minf(_master_duck,.64)
    elif tag in ["stall","warning"]: _master_duck = minf(_master_duck,.74)
    voice.bus=_buses[channel]
    if impact:
        voice.stream=BLASTS[_blast_index]
        _blast_index=(_blast_index+1)%BLASTS.size()
        strength=clampf(strength,0.,1.)
    else:voice.stream=clip[0]
    voice.pitch_scale = pitch
    voice.volume_linear = clip[1]*strength
    voice.play()

func _exit_tree() -> void:
    for player in _layers.values()+_voices+[_howl,_sample,_test]:
        player.stop()
    if is_instance_valid(nearby):nearby.stop()
    for bus in _buses:
        var idx:=AudioServer.get_bus_index(bus)
        if idx>0:AudioServer.remove_bus(idx)
    _buses.clear()

# One positional channel for the closest visible/audible passing aircraft.
var nearby: AudioStreamPlayer3D
var sounding: Node3D
func fly_by(bot:Node3D, listener:Camera3D):
    if not bot or not listener or bot.position.distance_squared_to(listener.position)>640.*640.:
        if is_instance_valid(nearby): nearby.stop()
        sounding=null
        return
    if not is_instance_valid(nearby) or nearby.get_parent()!=bot.get_parent():
        nearby=AudioStreamPlayer3D.new()
        nearby.bus=_buses[Channel.TRAFFIC]
        bot.get_parent().add_child(nearby)
        nearby.unit_size=165.
        nearby.max_distance=640.
        nearby.volume_db=-9.
        nearby.max_db=-8.
        nearby.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
    nearby.position=bot.position
    if bot!=sounding:
        sounding=bot
        nearby.stream=TRACKS[MOTORS[int(bot.get_meta("kind"))]]
        nearby.stream.loop=true
        nearby.pitch_scale=1.08
        nearby.play()

# Each UI gesture has one sound. Launch and mixer audition are handled at
# their source, so no UI transient is layered over those sounds.
func button(key:String,g):
    if key.begins_with("plus_row") and g.get("plus") and g.plus.active=="sonic":
        var n:=int(key.substr(8,1))
        if n<g.plus._sheet.size():
            var action:String=g.plus._sheet[n][0]
            if action in ["test_left","test_right"]:return
            if action=="night":
                toggle(night)
                return
    match key:
        "start","again","test_left","test_right":return
        "done","confirm_name","equip","adv_zero":cue("confirm")
        "back","menu","cancel":cue("back")
        "plane0","plane1","plane2":cue("select")
        "switch2":toggle(g.assist)
        "switch3":toggle(g.invert)
        "fps_show":toggle(g.show_fps)
        _:
            var i:=key.right(1).to_int()
            if key.begins_with("adv_switch") and i<6:
                var keys:=["thermal_guard","adaptive","show_chart","gyro","pad_enabled","show_state"]
                toggle(g.get(keys[i]))
            elif key.begins_with("inc") or key.begins_with("dec"):
                if is_instance_valid(g.screen) and g.screen.panel=="mix":return
                cue("click",.84,1.05 if key.begins_with("inc") else .93)
            else:cue("click")

func toggle(previous:bool):
    cue("off" if previous else "on")

func stereo_test(left:bool):
    _test.stop()
    _test.stream=Bank.CLIPS.test_left if left else Bank.CLIPS.test_right
    _test.play()

# Stereo early reflections stay on the engine bus. No extra source loops
# or extra mixer buses. A single tap pair is faded in/out near walls.
func reflection(bay:float,canyon:float):
    var i:=AudioServer.get_bus_index(_buses[Channel.ENGINE])
    if i<0:return
    var audible:=bay+canyon>.008
    if not _delay:
        if not audible:return
        _delay=AudioEffectDelay.new()
        _delay.tap1_delay_ms=39.
        _delay.tap1_pan=-.55
        _delay.tap2_delay_ms=166.
        _delay.tap2_pan=.57
        _delay.feedback_active=false
        AudioServer.add_bus_effect(i,_delay,0)
    if AudioServer.is_bus_effect_enabled(i,0)!=audible:
        AudioServer.set_bus_effect_enabled(i,0,audible)
    if not audible:return
    _delay.tap1_level_db=linear_to_db(maxf(.0001,.31*bay+.09*canyon))
    _delay.tap2_level_db=linear_to_db(maxf(.0001,.075*bay+.23*canyon))

func set_night(on:bool):
    if night==on:return
    night=on
    # Leave unrelated application buses and the user's master fader alone.
    for bus in _buses:
        var index:=AudioServer.get_bus_index(bus)
        if index<0:continue
        if not _compressors.has(bus):
            var c:=AudioEffectCompressor.new()
            c.threshold=-30.
            c.ratio=3.
            c.attack_us=2000.
            c.release_ms=186.
            c.gain=2.2
            _compressors[bus]=c
            AudioServer.add_bus_effect(index,c)
        var last:=AudioServer.get_bus_effect_count(index)-1
        AudioServer.set_bus_effect_enabled(index,last,on)
