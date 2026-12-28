extends SceneTree
# 4.7.2's forward WAV mixer can decode loop_end itself (audio_stream_wav.cpp,
# _mix_internal). Put a copy of frame zero there. This keeps the original
# period even when the end falls in the middle of a 128-frame decoder block.
const Mixer=preload("res://sound/audio.gd")
const Field=preload("res://sound/field.gd")
var checks:=0
var failures:=0
var total_frames:=0
var loops:=0

func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        push_error(label)
        failures+=1

func exercise(key:String,w:AudioStreamWAV):
    if w.loop_mode==AudioStreamWAV.LOOP_DISABLED:return
    loops+=1
    var pcm:=w.data
    var valid:=w.loop_mode==AudioStreamWAV.LOOP_FORWARD and w.loop_begin==0 and w.loop_end>0 and \
        w.format==AudioStreamWAV.FORMAT_16_BITS and not w.stereo and pcm.size()==2*(w.loop_end+1)
    expect(valid,key+" must have one extra PCM frame")
    if not valid:return # never invoke the mixer on an unguarded clip
    expect(pcm.decode_s16(w.loop_end*2)==pcm.decode_s16(0),key+" must wrap to frame zero")
    # Start just before the seam. Cross it at all three speeds and continue
    # for two full cycles. Request irregular chunks as well as Android's 1024.
    for scale in [.5,1.,1.72]:
        var playback:=w.instantiate_playback()
        playback.start(float(w.loop_end-32)/w.mix_rate)
        var budget:=ceili((2.*w.loop_end+512.)*AudioServer.get_mix_rate()/(w.mix_rate*float(scale)))
        var good:=true
        var energy:=0.
        var chunk:=0
        while budget>0:
            var count:=mini([128,1024,383,2048][chunk%4],budget)
            var out:=playback.mix_audio(scale,count)
            if out.size()!=count or not playback.is_playing():
                good=false
                break
            for i in range(0,count,31):
                if not out[i].is_finite():good=false
                energy+=out[i].length_squared()
            total_frames+=out.size()
            chunk+=1
            budget-=count
        expect(good and energy>0. and budget==0,key+" playback across seams at "+str(scale))
        playback.stop()

func _initialize():
    for bank in [Mixer.TRACKS,Field.CLIPS]:
        for key in bank:
            if bank[key] is AudioStreamWAV:
                exercise(key,bank[key])
    expect(loops==26,"all looped WAV assets were exercised")
    print("[WAV] ",loops," loops, ",total_frames," output frames, ",checks," checks, ",failures," failures")
    quit(1 if failures else 0)
