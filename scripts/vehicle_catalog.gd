class_name VehicleCatalog
## The garage: every drivable vehicle and how it handles.
## accel = engine push in m/s^2, top = top speed in m/s, grip = tarmac grip, offroad = grip and
## drag on dirt/sand/snow/grass, susp = suspension travel (m), soft = spring stiffness scale.
## drive: which wheels push (fwd, rwd or awd). sound: engine voice (see GameAudio.ENGINES). Models live in res://vehicles/<id>.glb.

const LIST := [
	{"id": "classic", "drive": "awd", "name": "Backroads Wagon", "blurb": "The trusty island wagon. Good at everything.",
		"kind": "classic", "mass": 1350.0, "accel": 6.8, "top": 45.0, "grip": 1.0, "offroad": 1.0,
		"susp": 0.5, "soft": 1.0, "steer": 34.0, "sound": "wagon"},
	{"id": "hyper", "drive": "rwd", "name": "Track Hypercar", "blurb": "Wings, slicks and a screaming V8. Grips like it is glued down.",
		"kind": "car", "mass": 1250.0, "accel": 11.0, "top": 82.0, "grip": 1.30, "offroad": 0.60,
		"susp": 0.30, "soft": 1.60, "steer": 31.0, "sound": "sport"},
	{"id": "v12", "drive": "awd", "name": "V12 Supercar", "blurb": "All-wheel drive, scissor doors and a howling V12.",
		"kind": "car", "mass": 1700.0, "accel": 10.6, "top": 78.0, "grip": 1.25, "offroad": 0.70,
		"susp": 0.32, "soft": 1.50, "steer": 31.0, "sound": "sport"},
	{"id": "berlinetta", "drive": "rwd", "name": "Turbo Berlinetta", "blurb": "Twin turbos, no driver aids, all attitude.",
		"kind": "car", "mass": 1250.0, "accel": 10.0, "top": 75.0, "grip": 1.18, "offroad": 0.65,
		"susp": 0.32, "soft": 1.50, "steer": 31.0, "sound": "sport"},
	{"id": "flat6", "drive": "awd", "name": "Flat-Six Turbo", "blurb": "Engine in the back, grip everywhere.",
		"kind": "car", "mass": 1550.0, "accel": 9.8, "top": 72.0, "grip": 1.22, "offroad": 0.75,
		"susp": 0.36, "soft": 1.40, "steer": 32.0, "sound": "sport"},
	{"id": "tuner", "drive": "rwd", "name": "Street Tuner", "blurb": "Big turbo, bigger wing. Born for the night.",
		"kind": "car", "mass": 1500.0, "accel": 8.8, "top": 66.0, "grip": 1.12, "offroad": 0.75,
		"susp": 0.36, "soft": 1.35, "steer": 33.0, "sound": "sport"},
	{"id": "sports", "drive": "rwd", "name": "GT Coupe", "blurb": "A tuned grand tourer with a big wing. Stay on the tarmac.",
		"kind": "car", "mass": 1350.0, "accel": 9.4, "top": 64.0, "grip": 1.22, "offroad": 0.72,
		"susp": 0.34, "soft": 1.45, "steer": 32.0, "sound": "sport"},
	{"id": "drifter", "drive": "rwd", "name": "Mountain Drifter", "blurb": "Light, rear-drive and balanced. Slide it down the passes.",
		"kind": "car", "mass": 950.0, "accel": 6.8, "top": 50.0, "grip": 0.95, "offroad": 0.85,
		"susp": 0.38, "soft": 1.25, "steer": 40.0, "sound": "small"},
	{"id": "hatch", "drive": "fwd", "name": "Hot Hatch", "blurb": "Light and twitchy. Loves to drift.",
		"kind": "car", "mass": 1050.0, "accel": 7.2, "top": 46.0, "grip": 0.92, "offroad": 0.9,
		"susp": 0.42, "soft": 1.1, "steer": 37.0, "sound": "small"},
	{"id": "muscle", "drive": "rwd", "name": "Big Block Muscle", "blurb": "Huge V8, skinny tires. Smoke them.",
		"kind": "car", "mass": 1700.0, "accel": 8.4, "top": 62.0, "grip": 0.98, "offroad": 0.85,
		"susp": 0.44, "soft": 1.05, "steer": 33.0, "sound": "v8"},
	{"id": "pony", "drive": "rwd", "name": "Pony Car", "blurb": "Modern muscle with racing stripes.",
		"kind": "car", "mass": 1600.0, "accel": 8.6, "top": 64.0, "grip": 1.08, "offroad": 0.80,
		"susp": 0.40, "soft": 1.20, "steer": 33.0, "sound": "v8"},
	{"id": "stainless", "drive": "rwd", "name": "Stainless Coupe", "blurb": "Gull-wing doors and brushed steel. Very 1985.",
		"kind": "car", "mass": 1250.0, "accel": 5.8, "top": 50.0, "grip": 0.98, "offroad": 0.85,
		"susp": 0.42, "soft": 1.10, "steer": 34.0, "sound": "small"},
	{"id": "spygt", "drive": "rwd", "name": "Gentleman's GT", "blurb": "A silver-screen classic for the coast road.",
		"kind": "car", "mass": 1450.0, "accel": 7.0, "top": 56.0, "grip": 1.00, "offroad": 0.80,
		"susp": 0.42, "soft": 1.10, "steer": 33.0, "sound": "sport"},
	{"id": "fifties", "drive": "rwd", "name": "Fifties Pickup", "blurb": "A rumbling classic. Chrome bumpers, soft springs.",
		"kind": "car", "mass": 1700.0, "accel": 5.6, "top": 42.0, "grip": 0.90, "offroad": 1.00,
		"susp": 0.50, "soft": 0.95, "steer": 34.0, "sound": "v8", "horn": "vintage_horn"},
	{"id": "runner", "drive": "awd", "name": "Desert Runner", "blurb": "Long-travel suspension. Fly over the dunes.",
		"kind": "car", "mass": 2700.0, "accel": 7.6, "top": 52.0, "grip": 1.00, "offroad": 1.40,
		"susp": 0.75, "soft": 0.70, "steer": 34.0, "sound": "v8", "horn": "car_horn_short_02", "roll": 7.0},
	{"id": "sixwheel", "drive": "awd", "name": "Six-Wheel 4x4", "blurb": "Six wheels, twin turbos, zero limits.",
		"kind": "car", "mass": 3800.0, "accel": 6.0, "top": 44.0, "grip": 1.02, "offroad": 1.42,
		"susp": 0.60, "soft": 0.85, "steer": 32.0, "sound": "v8", "horn": "truck_air_horn_02"},
	{"id": "boxy", "drive": "awd", "name": "Boxy 4x4", "blurb": "Square, luxurious and it goes anywhere.",
		"kind": "car", "mass": 2500.0, "accel": 7.2, "top": 50.0, "grip": 1.00, "offroad": 1.28,
		"susp": 0.55, "soft": 0.95, "steer": 34.0, "sound": "v8"},
	{"id": "utility", "drive": "awd", "name": "Big Utility 4x4", "blurb": "Wide, heavy and stubborn. Climbs anything.",
		"kind": "car", "mass": 3100.0, "accel": 5.4, "top": 40.0, "grip": 0.98, "offroad": 1.38,
		"susp": 0.60, "soft": 0.85, "steer": 33.0, "sound": "diesel"},
	{"id": "jeep", "drive": "awd", "name": "Trail Jeep", "blurb": "Built for dirt, sand and snow.",
		"kind": "car", "mass": 1450.0, "accel": 6.6, "top": 40.0, "grip": 1.0, "offroad": 1.3,
		"susp": 0.62, "soft": 0.85, "steer": 35.0, "sound": "v8"},
	{"id": "pickup", "drive": "rwd", "name": "Pickup Truck", "blurb": "Big engine, big grin.",
		"kind": "car", "mass": 1900.0, "accel": 6.6, "top": 44.0, "grip": 1.0, "offroad": 1.12,
		"susp": 0.56, "soft": 0.95, "steer": 33.0, "sound": "v8", "horn": "car_horn_short_02"},
	{"id": "monster", "drive": "awd", "name": "Monster Truck", "blurb": "Huge tires, huge jumps.",
		"kind": "car", "mass": 2600.0, "accel": 7.0, "top": 40.0, "grip": 1.05, "offroad": 1.35,
		"susp": 0.95, "soft": 0.6, "steer": 36.0, "sound": "v8", "horn": "truck_air_horn_01",
		"com_y": 0.62, "roll": 13.0},
	{"id": "camper", "drive": "rwd", "name": "Camper Van", "blurb": "Slow, steady, and full of good vibes.",
		"kind": "car", "mass": 1500.0, "accel": 5.6, "top": 37.0, "grip": 0.95, "offroad": 0.95,
		"susp": 0.5, "soft": 0.9, "steer": 33.0, "sound": "van"},
	{"id": "flatbed", "drive": "rwd", "name": "Flatbed Truck", "blurb": "A working truck with a long bed.",
		"kind": "car", "mass": 3000.0, "accel": 4.8, "top": 36.0, "grip": 0.95, "offroad": 0.95,
		"susp": 0.52, "soft": 1.0, "steer": 31.0, "sound": "diesel", "horn": "truck_air_horn_02"},
	{"id": "rv", "drive": "rwd", "name": "RV", "blurb": "Your house on wheels. Take the turns slowly.",
		"kind": "car", "mass": 3400.0, "accel": 4.0, "top": 33.0, "grip": 0.9, "offroad": 0.85,
		"susp": 0.5, "soft": 1.0, "steer": 31.0, "sound": "diesel", "horn": "bus_horn"},
	{"id": "hotdog", "drive": "rwd", "name": "Hot Dog Truck", "blurb": "Serving snacks at every viewpoint.",
		"kind": "car", "mass": 2600.0, "accel": 4.6, "top": 34.0, "grip": 0.9, "offroad": 0.85,
		"susp": 0.5, "soft": 1.0, "steer": 31.0, "sound": "diesel", "horn": "bulb_horn_01"},
	{"id": "atv", "drive": "awd", "name": "Quad Bike", "blurb": "Tiny, nimble and happiest off the road.",
		"kind": "car", "mass": 420.0, "accel": 8.0, "top": 31.0, "grip": 1.0, "offroad": 1.35,
		"susp": 0.4, "soft": 0.9, "steer": 38.0, "sound": "atv", "open": true},
	{"id": "scrambler", "drive": "rwd", "name": "Scrambler", "blurb": "A motorcycle for gravel, dirt and back roads.",
		"kind": "bike", "mass": 300.0, "accel": 8.6, "top": 43.0, "grip": 1.05, "offroad": 1.2,
		"susp": 0.42, "soft": 1.0, "steer": 30.0, "sound": "bike", "open": true},
	{"id": "sportbike", "drive": "rwd", "name": "Sport Bike", "blurb": "Very fast motorcycle. Lean into the bends.",
		"kind": "bike", "mass": 310.0, "accel": 10.8, "top": 62.0, "grip": 1.18, "offroad": 0.72,
		"susp": 0.34, "soft": 1.2, "steer": 28.0, "sound": "sportbike", "open": true},
	# tractor cabs: heavy, soft-sprung, and they tow the semi-trailers parked around the island
	# (see Trailers). hitch = fifth wheel, from tools/blender/export_rigs.py
	{"id": "semi", "drive": "rwd", "name": "Big Rig", "blurb": "Chrome stacks and a sleeper cab. Hitch up a trailer.",
		"kind": "car", "mass": 7000.0, "accel": 4.6, "top": 33.0, "grip": 0.94, "offroad": 0.85,
		"susp": 0.55, "soft": 0.75, "steer": 32.0, "sound": "diesel", "horn": "truck_air_horn_01", "roll": 7.0,
		"hull_floor": 0.45, "hitch": [0.0, 1.01, 2.53]},
	{"id": "boxrig", "drive": "rwd", "name": "Euro Hauler", "blurb": "A flat-nosed cab-over that turns on a dime.",
		"kind": "car", "mass": 6600.0, "accel": 4.6, "top": 32.0, "grip": 0.94, "offroad": 0.85,
		"susp": 0.55, "soft": 0.75, "steer": 34.0, "sound": "diesel", "horn": "truck_air_horn_02", "roll": 7.0,
		"hull_floor": 0.45, "hitch": [0.0, 1.01, 1.54]},
	{"id": "logger", "drive": "awd", "name": "Log Hauler", "blurb": "A six-wheel-drive cab for logging roads.",
		"kind": "car", "mass": 7200.0, "accel": 4.4, "top": 30.0, "grip": 0.96, "offroad": 1.1,
		"susp": 0.58, "soft": 0.72, "steer": 33.0, "sound": "diesel", "horn": "truck_air_horn_01", "roll": 7.0,
		"hull_floor": 0.45, "hitch": [0.0, 1.01, 1.72]},
	{"id": "tanker", "drive": "rwd", "name": "Road Tractor", "blurb": "A nimble little tractor unit for the tanker run.",
		"kind": "car", "mass": 5200.0, "accel": 4.8, "top": 32.0, "grip": 0.94, "offroad": 0.85,
		"susp": 0.5, "soft": 0.75, "steer": 34.0, "sound": "diesel", "horn": "truck_air_horn_02", "roll": 7.0,
		"hull_floor": 0.4, "hitch": [0.0, 0.96, 1.56]},
	# tow trucks: back up to a broken-down car's nose and HITCH to lift and tow it (see Jobs)
	{"id": "towtruck", "drive": "rwd", "name": "Wrecker", "blurb": "A heavy tow truck with a boom. Rescue stranded cars.",
		"kind": "car", "mass": 4200.0, "accel": 5.6, "top": 38.0, "grip": 0.96, "offroad": 0.95,
		"susp": 0.52, "soft": 0.9, "steer": 33.0, "sound": "diesel", "horn": "truck_air_horn_02",
		"hull_floor": 0.4, "hitch": [0.0, 0.75, 3.75], "hitch_kind": "tow"},
	{"id": "oldtow", "drive": "rwd", "name": "Classic Tow Truck", "blurb": "A fifties wrecker with chrome and a crane.",
		"kind": "car", "mass": 2400.0, "accel": 6.0, "top": 40.0, "grip": 0.92, "offroad": 0.95,
		"susp": 0.5, "soft": 0.95, "steer": 34.0, "sound": "v8", "horn": "vintage_horn",
		"hull_floor": 0.35, "hitch": [0.0, 0.65, 3.2], "hitch_kind": "tow"},
	# planes: GAS is the throttle, steering banks, and in the air DRIFT pulls up and BRAKE pushes
	# down. stall = slowest flying speed (m/s); gear = landing gear contact rows from
	# tools/blender/export_aircraft.py: [front z, front half track, rear z, rear half track]
	{"id": "bushplane", "drive": "rwd", "name": "Bush Plane", "blurb": "High wing, slow and steady. Lands almost anywhere.",
		"kind": "plane", "mass": 1100.0, "accel": 5.5, "top": 48.0, "stall": 17.0, "grip": 1.0, "offroad": 1.1,
		"susp": 0.4, "soft": 1.0, "steer": 30.0, "sound": "prop", "gear": [-2.86, 0.16, -0.96, 1.47]},
	{"id": "biplane", "drive": "rwd", "name": "Biplane", "blurb": "Two wings and an open cockpit. Loops for days.",
		"kind": "plane", "mass": 900.0, "accel": 6.0, "top": 46.0, "stall": 15.0, "grip": 1.0, "offroad": 1.1,
		"susp": 0.4, "soft": 1.0, "steer": 30.0, "sound": "prop", "gear": [-2.94, 0.97, 2.23, 0.18]},
	{"id": "warbird", "drive": "rwd", "name": "Warbird", "blurb": "A big propeller and a bigger engine.",
		"kind": "plane", "mass": 3400.0, "accel": 7.5, "top": 66.0, "stall": 22.0, "grip": 1.0, "offroad": 0.9,
		"susp": 0.4, "soft": 1.0, "steer": 28.0, "sound": "prop", "gear": [-1.53, 2.04, 2.89, 0.13]},
	{"id": "stealth", "drive": "rwd", "name": "Stealth Jet", "blurb": "Black, angular and very fast. Needs a long road.",
		"kind": "plane", "mass": 9000.0, "accel": 9.0, "top": 80.0, "stall": 28.0, "grip": 1.0, "offroad": 0.8,
		"susp": 0.4, "soft": 1.0, "steer": 26.0, "sound": "jet", "gear": [-3.18, 0.22, 1.41, 1.52]},
]


## Coin prices in the garage. Everyone starts with the Backroads Wagon (see Wallet); a coin you
## pick up is worth Coins.VALUE, so the cheapest buys take ten minutes or so of driving and the
## fastest cars a few hours.
const PRICES := {
	"classic": 0, "atv": 800, "hatch": 1000, "camper": 1200, "scrambler": 1200, "fifties": 1500,
	"pickup": 1500, "stainless": 1800, "jeep": 2000, "drifter": 2500, "hotdog": 2500, "flatbed": 2500,
	"rv": 3000, "spygt": 3500, "pony": 4000, "muscle": 4000, "boxy": 4500, "utility": 4500,
	"tuner": 5000, "sports": 6000, "runner": 6500, "monster": 7000, "sixwheel": 8000, "sportbike": 8000,
	"flat6": 9000, "berlinetta": 11000, "v12": 13000, "hyper": 15000,
	"tanker": 6000, "boxrig": 6500, "logger": 7000, "semi": 7500, "oldtow": 3500, "towtruck": 5000,
	"bushplane": 10000, "biplane": 12000, "warbird": 16000, "stealth": 20000,
}


static func price(id: String) -> int:
	return int(PRICES.get(id, 5000))


static func get_spec(id: String) -> Dictionary:
	for v in LIST:
		if v.id == id:
			return v
	return LIST[0]


## Vehicles whose models are in this build (the classic wagon is always there).
static func available() -> Array:
	var out := []
	for v in LIST:
		if v.kind == "classic" or ResourceLoader.exists("res://vehicles/%s.glb" % v.id):
			out.append(v)
	return out
