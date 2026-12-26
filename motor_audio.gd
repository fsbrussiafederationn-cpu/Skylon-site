extends Node
## Existing recordings, with throttle-controlled pitch and speed-controlled air noise.
## Call tick even while paused so the mixer can fade out and release its players.

const SPORT: AudioStreamWAV = preload("res://assets/audio/motor_sport.wav")
const LIGHT: AudioStreamWAV = preload("res://assets/audio/motor_light.wav")
const AIR: AudioStreamOggVorbis = preload("res://assets/audio/air.ogg")

var _sport: AudioStreamPlayer
var _light: AudioStreamPlayer
var _air: AudioStreamPlayer
var _power := 0.0
var _speed := 0.0

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 _sport = _player(SPORT, "Sport")
 _light = _player(LIGHT, "Light")
 _air = _player(AIR, "Air")

func _player(source: AudioStream, label: String) -> AudioStreamPlayer:
 var player := AudioStreamPlayer.new()
 player.name = label
 # Keep looping local to this player, independent of editor import defaults.
 player.stream = source.duplicate()
 if player.stream is AudioStreamWAV:
  var clip := player.stream as AudioStreamWAV
  clip.loop_begin = 0
  clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
  clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
 else:
  (player.stream as AudioStreamOggVorbis).loop = true
 player.volume_linear = 0.0
 add_child(player)
 return player

func _mix(player: AudioStreamPlayer, pitch: float, gain: float, blend: float) -> void:
 var level := lerpf(player.volume_linear, gain, blend)
 if gain <= 0.0 and level < 0.001:
  if player.playing:
   player.stop()
  player.volume_linear = 0.0
  return
 player.pitch_scale = pitch
 player.volume_linear = level
 if not player.playing:
  player.play()

func tick(delta: float, flying: bool, throttle: float, speed_mps: float, kvn: bool, volume: float) -> void:
 if not is_node_ready() or delta <= 0.0:
  return
 var dt := minf(0.1, delta)
 var master := clampf(volume, 0.0, 1.0) if flying else 0.0
 var input := clampf(throttle, 0.0, 1.0)
 # Let the recorded rotors accelerate a little faster than they coast down.
 var response := 0.063 if input > _power else 0.105
 _power = lerpf(_power, input if flying else 0.0, 1.0 - exp(-dt / response))
 _speed = lerpf(_speed, maxf(speed_mps, 0.0) if flying else 0.0, 1.0 - exp(-dt / 0.18))
 var pitch := 0.495 + 0.985 * _power
 var level := master * (0.125 + 0.80 * pow(_power, 0.86))
 var blend := 1.0 - exp(-dt / 0.035)
 _mix(_sport, pitch, 0.0 if kvn else level, blend)
 _mix(_light, pitch * 1.115, level if kvn else 0.0, blend)
 var air := clampf((_speed - 1.5) / 28.0, 0.0, 1.0)
 _mix(_air, 0.82 + 0.36 * air, master * 0.29 * air, 1.0 - exp(-dt / 0.066))
