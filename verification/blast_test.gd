extends SceneTree
# The supplied recording contains many events. Every cut should contain
# exactly one isolated envelope. Then verify the real output and routing.
const Mixer=preload("res://sound/audio.gd")
var m=Mixer.new()
var checks:=0
var bad:=0

func _initialize():call_deferred("_start")
func expect(valid:bool,what:String):
    checks+=1
    if not valid:
        push_error(what)
        bad+=1

func active()->Array:
    var result:=[]
    for p in m._voices:
        if p.playing and p.stream in Mixer.BLASTS:result.append(p)
    return result

func clip(stream:AudioStreamWAV):
    var pcm:=stream.data
    var samples:=pcm.size()/2
    var peak:=0
    var first:=-1
    var early:=0.
    var late:=0.
    for i in samples:
        var v:=absi(pcm.decode_s16(2*i))
        peak=maxi(peak,v)
        if first<0 and v>3900:first=i
        if i<stream.mix_rate*.125:early+=float(v*v)
        if i>stream.mix_rate*.22:late=maxf(late,v)
    expect(not stream.stereo and stream.mix_rate==22050 and stream.loop_mode==0,"non-looping mono")
    expect(stream.get_length()>.75 and stream.get_length()<1.25,"full hit and short tail")
    expect(pcm.decode_s16(0)==0 and pcm.decode_s16(2*samples-2)==0,"silent edit boundaries")
    expect(first>0 and first<stream.mix_rate*.022,"no dead air at start")
    expect(peak<25000 and peak>20000,"peak headroom")
    expect(late<float(peak)*.51,"no second independent impact")
    var rms:=sqrt(early/(stream.mix_rate*.125))/32768.
    expect(rms>.25 and rms<.40,"consistent impact energy")

func _start():
    root.add_child(m)
    m.apply_mix([0.,0.,0.,0.,0.,1.,0.,0.])
    var cap:=AudioEffectCapture.new()
    cap.buffer_length=1.6
    var slot:=AudioServer.get_bus_effect_count(0)
    AudioServer.add_bus_effect(0,cap)
    await create_timer(.11).timeout
    cap.clear_buffer()
    for i in 3:
        var stream:AudioStreamWAV=Mixer.BLASTS[i]
        clip(stream)
        m.cue("blast",1.,1.)
        m.cue("blast",1.,1.)
        var playing:=active()
        expect(playing.size()==1,"single voice and duplicate coalescing")
        if playing.size()==1:
            expect(playing[0].stream==stream,"next cut")
            expect(playing[0].bus==m._buses[Mixer.Channel.EFFECTS],"effects fader")
        await create_timer(.285).timeout
    var peak:=0.
    var n:=cap.get_frames_available()
    for s in cap.get_buffer(n):peak=maxf(peak,maxf(absf(s.x),absf(s.y)))
    expect(n>0 and peak>.26 and peak<.70,"master output without clipping")
    print("[Blast] ",n," frames, master peak ",peak)
    m.cue("blast",.17,1.)
    var voices:=active()
    expect(voices.size()==1 and voices[0].stream==Mixer.BLASTS[0],"cyclic cuts")
    expect(voices.size()==1 and voices[0].volume_linear<.12,"distant gain")
    for p in voices:p.stop()
    m.apply_mix([0.,0.,0.,0.,0.,0.,0.,0.])
    m.cue("blast")
    expect(active().is_empty(),"effects muted")
    AudioServer.remove_bus_effect(0,slot)
    m.queue_free()
    await create_timer(.3).timeout
    print("[Blast] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
