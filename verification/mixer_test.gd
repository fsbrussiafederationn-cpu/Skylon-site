extends SceneTree
# Headless audio graph checks. A physical output device is not required.
const Mix=preload("res://sound/audio.gd")
const Pilot=preload("res://flight/player.gd")
const DT:=1./60.
var m=Mix.new()
var p=Pilot.new()
var checks:=0
var failures:=0

func _initialize():call_deferred("_start")
func expect(valid:bool,label:String):
    checks+=1
    if not valid:
        push_error(label)
        failures+=1

func active(cue:String) -> AudioStreamPlayer:
    for v in m._voices:
        if v.playing and v.stream==m.FX[cue][0]:return v
    return null

func clear_fx():
    for v in m._voices:v.stop()

func check_mix():
    var master:=AudioServer.get_bus_volume_db(0)
    var mix:=[.11,.22,.33,.44,.55,.66,.77,.88]
    m.apply_mix(mix)
    for i in 8:
        var n:=AudioServer.get_bus_index(m._buses[i])
        expect(n>0 and not AudioServer.is_bus_mute(n),"active category %d"%i)
        expect(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(n)),mix[i]),"independent gain")
        mix[i]=0.
        m.apply_mix(mix)
        expect(AudioServer.is_bus_mute(n),"mute")
        mix[i]=1.
    for i in 10:mix[0]-=.1
    m.apply_mix(mix)
    expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(m._buses[0])),"zero after 10 menu decrements")
    m.apply_mix([-1.,2.,NAN,null])
    expect(m._mix==[0.,1.,1.,1.,1.,1.,1.,1.],"invalid or incomplete mix")
    m.apply_mix([])
    expect(AudioServer.get_bus_volume_db(0)==master,"unchanged master")
    for tag in m.TRACKS:
        expect(m._layers[tag].bus==m._buses[m._channel(tag)],"loop channel "+tag)
    for tag in m.FX:
        clear_fx()
        m.cue(tag)
        var v:=active(tag)
        expect(v!=null and v.bus==m._buses[m._channel(tag)],"cue channel "+tag)
    clear_fx()
    m.apply_mix([1.,1.,1.,1.,1.,1.,0.])
    m.cue("click")
    expect(active("click")==null,"muted interface skips playback")
    m.apply_mix([])
    m.cue("click")
    expect(active("click")!=null,"interface audible again")
    clear_fx()

func check_samples():
    var assets:=[]
    for tag in m.TRACKS:
        var sound=m.TRACKS[tag]
        if sound is AudioStreamWAV:
            var pcm:PackedByteArray=sound.data
            expect(sound.loop_mode==AudioStreamWAV.LOOP_FORWARD and sound.loop_begin==0 and
                (sound.loop_end+1)*2==pcm.size() and pcm.decode_s16(sound.loop_end*2)==pcm.decode_s16(0),"full loop with guard frame "+tag)
            assets.append(sound)
    for tag in m.FX:
        var sound=m.FX[tag][0]
        if sound is AudioStreamWAV:
            expect(sound.loop_mode==AudioStreamWAV.LOOP_DISABLED,"one shot "+tag)
            assets.append(sound)
    expect(assets.size()==23,"new tactile, canopy and game FX resources")
    var bytes:=0
    var hashes:=[]
    for a in assets:
        var data:PackedByteArray=a.data
        var peak:=0
        var energy:=0.
        for i in range(0,data.size(),2):
            var x:=absi(data.decode_s16(i))
            peak=maxi(peak,x)
            energy+=x*x
        var rms:=sqrt(2.*energy/data.size())/32768.
        expect(peak<30000 and rms>.02 and rms<.42,"level and headroom "+a.resource_name)
        var tap:bool=a.resource_name.begins_with("key_")
        expect((a.mix_rate==22050 or (not tap and a.mix_rate==12000)) and not a.stereo and a.get_length()>(.045 if tap else .1),"duration and format")
        var h:=hash(data)
        expect(h not in hashes,"distinct sample "+a.resource_name)
        hashes.append(h)
        bytes+=data.size()
    print("[Mixer] ",assets.size()," original layers, ",bytes," bytes PCM")

func frame(altitude:=500.):
    m.monitor(p,DT,altitude)
    m.mix_state("flight",0,p.engine,p.speed,p.airborne,DT)

func check_motion():
    p.air_start(0,Vector3(0,500,0),0.)
    frame()
    expect(active("contact")==null and active("latch")==null and m._rush==0.,"no false clicks at spawn")
    p.gear=.41
    p.flap=.77
    frame()
    expect(m._layers.pump.playing and m._layers.screw.playing,"two separate actuators")
    var down_pitch:float=m._pump_pitch
    p.gear=1.
    frame()
    expect(active("latch")!=null,"full extension latch")
    clear_fx()
    frame()
    expect(active("latch")==null and m._pump==0. and m._screw==0.,"stationary surfaces")
    p.gear=.73
    frame()
    expect(m._pump_pitch>down_pitch,"directional gear")
    p.gear=0.
    frame()
    expect(active("latch")!=null,"full retraction latch")
    clear_fx()
    frame(9.)
    expect(m._layers.rush.playing and m._rush>.9,"low pass")
    frame(250.)
    expect(m._rush==0.,"clear of terrain")
    p.velocity=Vector3.RIGHT*p.speed
    frame()
    expect(m._buffet>.8 and m._layers.buffet.playing,"canopy at high incidence")
    p.stalled=true
    frame()
    expect(active("stall")!=null,"stall warning")
    clear_fx()
    for _i in 60:frame()
    expect(active("stall")==null,"stall warning cooldown")
    p.stalled=false
    p.velocity=Vector3(0,-5,-65)
    p.gear=1.
    p.speed=65.
    frame()
    expect(active("settle")!=null,"stall recovery")
    p.airborne=false
    p.velocity=Vector3(0,0,-65)
    frame()
    expect(active("contact")!=null,"touchdown sound")
    clear_fx()
    for _i in 17:frame()
    expect(active("contact")==null and active("seam")!=null,"ground seam cadence, no repeated contact")
    p.speed-=25.*DT
    frame()
    expect(m._braking>.90 and m._layers.friction.playing,"braking layer")
    for _i in 150:m.mix_state("end",0,0.,0.,false,DT)
    for layer in m._layers.values():
        expect(not layer.playing,"silence in pause")
    for total in [6,8,11,12,13]:
        var last:=0.
        for i in range(1,total+1):
            clear_fx()
            m.gate(i,total)
            var v:=active("chime")
            expect(v!=null and v.pitch_scale>last,"increasing gate pitch")
            last=v.pitch_scale
        expect(is_equal_approx(last,2.),"finish octave")

func check_nearby():
    var bot:=Node3D.new()
    var cam:=Camera3D.new()
    root.add_child(bot)
    root.add_child(cam)
    bot.set_meta("kind",2)
    bot.position=Vector3(0,0,-300)
    m.fly_by(bot,cam)
    expect(m.nearby.playing and m.nearby.bus==m._buses[3],"flyby channel")
    bot.position.z=-700.
    m.fly_by(bot,cam)
    expect(not m.nearby.playing,"flyby out of range")
    m.nearby.queue_free()
    bot.queue_free()
    cam.queue_free()

func check_capture():
    var capture:=AudioEffectCapture.new()
    capture.buffer_length=.6
    var e:=AudioServer.get_bus_effect_count(0)
    AudioServer.add_bus_effect(0,capture)
    m.apply_mix([0.,0.,0.,0.,0.,0.,0.,0.])
    await create_timer(.14).timeout
    capture.clear_buffer()
    await create_timer(.19).timeout
    var muted:=capture.get_buffer(capture.get_frames_available())
    expect(not muted.is_empty(),"muted audio was mixed")
    m.apply_mix([])
    capture.clear_buffer()
    await create_timer(.19).timeout
    var open:=capture.get_buffer(capture.get_frames_available())
    AudioServer.remove_bus_effect(0,e)
    var silent:=0.
    var loud:=0.
    for sample in muted:silent=maxf(silent,sample.length())
    for sample in open:loud=maxf(loud,sample.length())
    print("[Capture] mute: ",silent," / open: ",loud)
    expect(silent<.00001,"silence on Master when all groups are muted")
    expect(loud>.002 and loud<1.,"active output after restoring the mix")

func check_ui():
    clear_fx()
    m.button("plane0",null)
    expect(active("select") and not active("click"),"single aircraft selection")
    m.toggle(false)
    m.toggle(true)
    expect(active("on") and active("off"),"distinct switches")
    m.button("back",null)
    m.button("done",null)
    expect(active("back") and active("confirm"),"confirm and return")
    clear_fx()
    m.reflection(.9,.0)
    var engine:=AudioServer.get_bus_index(m._buses[0])
    expect(m._delay and AudioServer.is_bus_effect_enabled(engine,0),"hangar delay")
    expect(m._delay.tap1_level_db>m._delay.tap2_level_db,"close reflection")
    m.reflection(0.,.76)
    expect(m._delay.tap2_level_db>m._delay.tap1_level_db,"distant reflection")
    m.reflection(0.,0.)
    expect(not AudioServer.is_bus_effect_enabled(engine,0),"open sky disables effect")
    m.set_night(true)
    expect(AudioServer.is_bus_effect_enabled(engine,1) and m._compressors.size()==8,"night mix")
    m.set_night(false)
    expect(not AudioServer.is_bus_effect_enabled(engine,1),"normal mix")
    for left in [true,false]:
        m.stereo_test(left)
        var sample:AudioStreamWAV=m._test.stream
        var energy:=[0,0]
        for j in range(0,sample.data.size(),4):
            for i in 2:energy[i]+=absi(sample.data.decode_s16(j+i*2))
        expect(sample.stereo and energy[int(left)]==0 and energy[int(not left)]>10000,"stereo side")
    m._test.stop()

func check_preview():
    for i in 8:
        m.preview(i)
        m.mix_state("end",1,0.,0.,false,DT)
        expect(m._sample.playing and m._sample.bus==m._buses[i],"audition channel "+str(i))
    m.mix_state("flight",1,.71,153.,true,DT)
    expect(not m._sample.playing,"resume stops audition")
    m.preview(0)
    for i in 45:m.mix_state("end",1,0.,0.,false,DT)
    expect(not m._sample.playing,"short fade-out")

func _start():
    var prior:=AudioServer.bus_count
    root.add_child(m)
    root.add_child(p)
    expect(AudioServer.bus_count==prior+8,"eight mixer categories")
    await check_capture()
    check_mix()
    check_samples()
    check_motion()
    check_nearby()
    check_ui()
    check_preview()
    m.queue_free()
    p.queue_free()
    await create_timer(.24).timeout
    expect(AudioServer.bus_count==prior,"bus cleanup")
    print("[Mixer] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
