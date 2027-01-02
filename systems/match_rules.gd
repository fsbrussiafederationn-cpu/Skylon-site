extends RefCounted
## Rules of the solo points game. Independent of aircraft handling and camera FOV.
const PARKED_DESTRUCTIBLE:=false
const MAX_PARKED:=28
const TAG_RANGE:=3000.
const GRADES:=["Курсант","Лётчик","Опытный","Ас"]
# Arcade behaviour tiers, from forgiving to intense.
const RIVAL_CHANCE:=[.17,.32,.43,.55]
const RIVAL_BREAK:=[3.9,2.9,2.3,1.9]
const RIVAL_TAPS:=[3,4,5,6]
const RIVAL_RADIUS:=1200.
const PULSE_SPEED:=1180.
const PULSE_RANGE:=1357.
const PIPS:=4
const FOCUS_RADIUS:=.268 # Radius on a unit-size virtual HUD.
const CHARGE:=1.5
const TAG_DELAY:=5.
const CLIP_RAMP:=1.75
const CLIP_MULTIPLIER:=1.8
const CLIP_MAX_AGE:=9.
const CLIP_HOVER_FLOOR:=85.
const PROP_CLIP_FLOOR:=131. # Arcade mounts on the slow piston aircraft.
const CLIP_TURN:=2.1
# One aircraft-length scoring bubble for an already locked arcade target.
const CLIP_TOUCH:=22.
const CLIP_SALVO_GAP:=.20
const CLIP_SALVO_COUNT:=60
const BREAK_CHANCE:=.24
const BREAK_DELAY:=.36
const BREAK_REST:=9.
