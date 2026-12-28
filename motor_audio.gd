extends Node
## Recorded field audio. Source and edit details are in licenses/Audio.txt.
## Call tick even while paused so the mixer can fade out and release its players.

const SPORT: AudioStreamWAV = preload("res://assets/audio/motor_sport.wav")
const LIGHT: AudioStreamWAV = preload("res://assets/audio/motor_light.wav")
const AIR: AudioStreamOggVorbis = preload("res://assets/audio/air.ogg")

const FOREST: AudioStreamOggVorbis = preload("res://assets/audio/forest.ogg")
const DISTANT = [
 preload("res://assets/audio/distant1.ogg"),
 preload("res://assets/audio/distant2.ogg"),
 preload("res://assets/audio/distant3.ogg")
]
# An empty slot deliberately leaves only environmental sounds for this aircraft.
# Only add new clips when the source identifies that model and permits redistribution.
const HEXA:AudioStreamOggVorbis=preload("res://assets/audio/motor_vampire.ogg")
const MOTORS = [SPORT, LIGHT, HEXA, null, null]
const LABELS = ["Sport", "Light", "Vampire", "DJI", "ROI"]

var profile: int = 0
var _voices: Array[AudioStreamPlayer] = []
var _forest: AudioStreamPlayer
var _distant := AudioStreamPlayer.new()
var _next_distant := 8.0
var _rng := RandomNumberGenerator.new()
var _sport: AudioStreamPlayer
var _light: AudioStreamPlayer
var _air: AudioStreamPlayer
var _power := 0.0
var _speed := 0.0

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 for i in MOTORS.size():
  _voices.append(_player(MOTORS[i], LABELS[i]) if has_motor(i) else null)
 _sport = _voices[0]
 _light = _voices[1]
 _air = _player(AIR, "Air")
 _forest = _player(FOREST, "Forest")
 var recordings := AudioStreamRandomizer.new()
 recordings.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
 for clip in DISTANT:
  recordings.add_stream(-1, clip)
 _distant.name = "Distant"
 _distant.stream = recordings
 add_child(_distant)

func has_motor(index: int) -> bool:
 return index >= 0 and index < MOTORS.size() and MOTORS[index] != null

func ambience(dt: float, active: bool, volume: float, altitude: float = 0.0, combat: bool = true) -> void:
 if not is_node_ready() or dt <= 0.0:
  return
 var gain := clampf(volume, 0.0, 1.0) if active else 0.0
 var ground := 1.0 - smoothstep(2.0, 135.0, altitude)
 _mix(_forest, 1.0, gain * (0.055 + ground * 0.25), 1.0 - exp(-dt * 13.0))
 if gain <= 0.001 or not combat:
  if _distant.playing:
   _distant.stop()
  return
 _distant.volume_linear = gain * (0.046 + ground * 0.078)
 _next_distant -= minf(dt, 0.15)
 if _next_distant <= 0.0:
  _distant.play()
  _next_distant = _rng.randf_range(14.0, 38.0)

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
 if profile==2:response=.20 if input>_power else .32
 _power = lerpf(_power, input if flying else 0.0, 1.0 - exp(-dt / response))
 _speed = lerpf(_speed, maxf(speed_mps, 0.0) if flying else 0.0, 1.0 - exp(-dt / 0.18))
 var pitch := 0.495 + 0.985 * _power
 var level := master * (0.125 + 0.80 * pow(_power, 0.86))
 var blend := 1.0 - exp(-dt / 0.035)
 # Keep the boolean selector for existing two-drone callers.
 var selected := int(kvn) if profile == 0 else profile
 for i in _voices.size():
  var voice := _voices[i]
  if voice == null:
   continue
  if i != selected:
   if voice.playing:
    voice.stop()
   voice.volume_linear = 0.0
   continue
  if i==2:
   # В записи уже есть биения шести винтов. С газом преимущественно
   # меняется громкость, чтобы основной тон оставался низким.
   _mix(voice,.79+.35*_power,master*(.24+.71*_power),1.-exp(-dt/.085))
  else:
   _mix(voice, pitch * (1.115 if i == 1 else 1.0), level, blend)
 var air := clampf((_speed - 1.5) / 28.0, 0.0, 1.0)
 _mix(_air, 0.82 + 0.36 * air, master * 0.29 * air, 1.0 - exp(-dt / 0.066))
