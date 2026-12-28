extends RefCounted
## Original, procedural arcade percussion. Build once when loading the scene,
## then reuse the same PCM stream for each beat. No files or global RNG state.
const RATE := 22050
const SAMPLES := 3749

static func build() -> AudioStreamWAV:
    var rng := RandomNumberGenerator.new()
    rng.seed = 934851
    var pcm := PackedByteArray()
    pcm.resize(SAMPLES * 2)
    var air := 0.0
    var grain := 0.0
    var body := 0.0
    var low := 0.0
    var dc := 0.0
    var soft := 0.0
    for i in SAMPLES:
        var t := float(i) / RATE
        # The noise bands share one excitation. Upper partials fade first.
        var noise := rng.randf_range(-1.0, 1.0)
        air += 0.76 * (noise - air)
        grain += 0.36 * (air - grain)
        body += 0.11 * (grain - body)
        low += 0.035 * (body - low)
        var snap := (air - grain) * 1.72 * exp(-157.0 * t)
        var crack := (grain - body) * 2.45 * exp(-68.0 * t)
        var wash := (body - low) * 3.80 * exp(-29.0 * t)
        # A low thud with some weight in the phone speaker band.
        var phase := TAU * (98.0 * t + 0.91 * (1.0 - exp(-155.0 * t)))
        var thud := (0.81 * sin(phase) + 0.37 * sin(phase * 2.09)) * exp(-54.0 * t)
        # Two short, inharmonic metallic taps after the initial impact.
        var tap := maxf(t - 0.022, 0.0)
        var clack := (0.29 * sin(4210.0 * tap) + 0.18 * sin(8673.0 * tap)) * exp(-170.0 * tap)
        tap = maxf(t - 0.054, 0.0)
        clack += (0.12 * sin(2784.0 * tap) + 0.11 * sin(6891.0 * tap)) * exp(-140.0 * tap)
        var hit := tanh(1.48 * (snap + crack + wash + thud + clack))
        dc += 0.012 * (hit - dc)
        soft += 0.74 * (hit - dc - soft)
        var window := smoothstep(0.0, 0.00034, t) * (1.0 - smoothstep(0.122, 0.169, t))
        pcm.encode_s16(i * 2, roundi(soft * 0.59 * 32767.0 * window))
    var sample := AudioStreamWAV.new()
    sample.format = AudioStreamWAV.FORMAT_16_BITS
    sample.mix_rate = RATE
    sample.data = pcm
    return sample
