extends SceneTree
# Exercise the mixer without constructing a campaign or relying on a sound card.
var failures := 0

func _initialize() -> void:
 call_deferred("_test")

func check(ok: bool, message: String) -> void:
 if not ok:
  failures += 1
 print("PASS " if ok else "FAIL ", message)

func _test() -> void:
 var audio := preload("res://motor_audio.gd").new()
 root.add_child(audio)
 await process_frame
 check(audio.has_motor(0) and audio.has_motor(1), "Existing recordings available")
 check(not audio.has_motor(-1) and not audio.has_motor(5), "Out of range returns false")
 audio.tick(.08, true, .14, 0., false, 1.)
 var quiet := audio._sport.volume_linear
 var low_pitch := audio._sport.pitch_scale
 audio.tick(.08, true, 1., 0., false, 1.)
 check(audio._sport.volume_linear > quiet and audio._sport.pitch_scale > low_pitch, "Motor responds to throttle")
 audio.profile = 1
 audio.tick(.08, true, .5, 6., true, 1.)
 check(audio._light.playing and not audio._sport.playing, "Switching aircraft stops the previous loop")
 audio.profile=2
 for i in 12:audio.tick(.1,true,.12,0.,false,1.)
 var heavy=audio._voices[2]
 var idle:float=heavy.volume_linear
 var bass:float=heavy.pitch_scale
 check(audio.has_motor(2) and heavy.playing and heavy.stream.loop and not audio._light.playing,"Looped hexacopter recording")
 for i in 12:audio.tick(.1,true,1.,0.,false,1.)
 check(heavy.volume_linear>idle*2. and heavy.pitch_scale>bass and heavy.pitch_scale<1.15,"Throttle adds gain without FPV whine")
 for index in [3,4]:
  audio.profile = index
  audio.tick(.1, true, .75, 38., false, 1.)
  audio.ambience(.1, true, 1., 14.)
  check(not audio.has_motor(index) and not audio._sport.playing and not audio._light.playing, "No substitute motor for profile %d" % index)
  check(audio._air.playing and audio._forest.playing, "Wind and surroundings remain audible")
 audio._next_distant = 0.
 audio.ambience(.1, true, 1., 0., false)
 check(not audio._distant.playing, "Ambient action can be disabled")
 audio.ambience(.1, true, 1.)
 check(audio._distant.playing, "Recorded distant effect plays")
 for _frame in 35:
  audio.tick(.04, false, 0., 0., false, 1.)
  audio.ambience(.04, false, 1.)
 check(not audio._distant.playing and not audio._air.playing and not audio._forest.playing, "Pause fades field sound")
 for key in preload("res://field_effects.gd").RECORDINGS:
  var valid := true
  for clip in preload("res://field_effects.gd").RECORDINGS[key]:
   valid = valid and clip.get_length() > .1 and clip.resource_path.begins_with("res://assets/audio/")
  check(valid, "Packaged samples for " + key)
 audio.queue_free()
 # The dummy mixer runs in real time, including under --fixed-fps.
 await process_frame
 OS.delay_msec(300)
 await process_frame
 print("Failures: ", failures)
 quit(failures)
