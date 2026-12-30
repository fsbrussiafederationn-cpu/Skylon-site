extends RefCounted
## Attribution for the hangar and the airborne stores.
const ARTIST:="manilov.ap"
const LICENCE:="https://creativecommons.org/licenses/by/4.0/"
const NAMES:=["F14","Yak-38","B17","Pby","CC BY 4.0","Jarlan Perez","Poly by Google","CC BY 3.0"]
const KEYS:=["af915a32b088402f8b22e31f93af09af","7cf4151540e748b49015700e9ac3499a","15d99f2396f7464cb2fb4098f2c234af","f6014246a64c40e99b70f6fc406afa4d"]
static func link(i:int)->String:
    match i:
        5:return "https://poly.pizza/m/1Xid2Qhqn2s"
        6:return "https://poly.pizza/m/dPVCvXP-S58"
        7:return "https://creativecommons.org/licenses/by/3.0/"
    return "https://sketchfab.com/models/"+KEYS[i] if i>=0 and i<4 else LICENCE
