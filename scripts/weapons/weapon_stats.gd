class_name WeaponStats
## How each weapon shoots, handles and reloads. Keyed by the weapon's asset
## folder. All points are in the weapon pivot's space (metres; barrel along -Z,
## +Y up, +X right), measured on the models.

##
## "hold" is where the hands go (weapon_hold_modifier.gd): the trigger; the
## right hand's turn around it (degrees) and shift; the point under the
## fore-end where the left palm rests, how far its fingers point forward
## (yaw) and the palm's tilt (roll).

const STATS := {
	"kar98k": {
		"hold": {
			"trigger": Vector3(-0.0105, 0.0, -0.0775), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"support": Vector3(-0.0105, 0.016, -0.33), "support_yaw": 35.0, "support_roll": -25.0,
		},
		"mode": "bolt",            # bolt: work the bolt after every shot
		"rpm": 44.0,
		"magazine": 5, "reserve": 60,
		"damage": 100.0, "headshot": 2.0, "limb": 0.7,
		"spread_hip": 2.6, "spread_aim": 0.03,   # cone half-angle, degrees
		"recoil": Vector2(2.6, 0.7),             # camera climb, sideways (degrees)
		"kick": Vector3(0.055, 4.5, 1.2),        # gun: back (m), muzzle up, roll (degrees)
		"weight": 1.0,                           # heavier guns lag more behind the view
		"aim_time": 0.30, "aim_fov": 50.0,
		"equip_time": 0.55,
		"reload": "clip", "reload_time": 3.1, "clip_rounds": Vector2i(1, 5),
		"rear_sight": Vector3(-0.0105, 0.0895, -0.316),
		"front_sight": Vector3(-0.0105, 0.0915, -0.815),
		"eye_relief": 0.37,                      # eye to rear sight (m)
		"muzzle": Vector3(-0.0105, 0.0725, -0.84),
		"breech": Vector3(-0.0105, 0.082, -0.185),
		"flash": 1.0,
		# Model parts that slide and turn with the bolt.
		"bolt_parts": ["defaultMaterial", "defaultMaterial3", "defaultMaterial15", "defaultMaterial16",
			"defaultMaterial17", "defaultMaterial30", "defaultMaterial35", "defaultMaterial36", "defaultMaterial40"],
		"bolt_axis": Vector3(-0.0105, 0.071, 0.0),
		"bolt_handle": Vector3(0.0275, 0.037, -0.1025),
	},
	"m1_garand": {
		"hold": {
			"trigger": Vector3(-0.0069, -0.01, -0.065), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"support": Vector3(-0.0069, 0.022, -0.34), "support_yaw": 35.0, "support_roll": -25.0,
		},
		"mode": "semi",
		"rpm": 330.0,
		"magazine": 8, "reserve": 80,
		"damage": 70.0, "headshot": 2.5, "limb": 0.7,
		"spread_hip": 2.8, "spread_aim": 0.05,
		"recoil": Vector2(1.7, 0.6),
		"kick": Vector3(0.045, 3.4, 1.0),
		"weight": 1.0,
		"aim_time": 0.30, "aim_fov": 52.0,
		"equip_time": 0.55,
		"reload": "clip", "reload_time": 2.9, "clip_rounds": Vector2i(2, 4),
		"empty_sound": "garand_ping",
		"rear_sight": Vector3(-0.0069, 0.096, -0.085),
		"front_sight": Vector3(-0.0069, 0.096, -0.788),
		"eye_relief": 0.12,
		"muzzle": Vector3(-0.0069, 0.072, -0.835),
		"breech": Vector3(-0.0045, 0.080, -0.178),
		"flash": 1.0,
		# The bolt and the operating rod with its handle are part of bigger
		# meshes; these boxes pick them out.
		"slide_bolt": AABB(Vector3(-0.0215, 0.0613, -0.2267), Vector3(0.0350, 0.0182, 0.0962)),
		"slide_rod": AABB(Vector3(-0.0075, 0.0485, -0.5215), Vector3(0.0400, 0.0365, 0.3230)),
		"slide_travel": 0.085,
		"bolt_handle": Vector3(0.028, 0.056, -0.212),
	},
	"thompson_m1a1": {
		"hold": {
			"trigger": Vector3(-0.003, 0.024, -0.232), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"support": Vector3(-0.0035, 0.040, -0.44), "support_yaw": 35.0, "support_roll": -12.0,
		},
		"mode": "auto",
		"rpm": 700.0,
		"magazine": 30, "reserve": 180,
		"damage": 34.0, "headshot": 2.5, "limb": 0.75,
		"spread_hip": 3.2, "spread_aim": 0.35,
		"recoil": Vector2(0.55, 0.38),
		"kick": Vector3(0.022, 1.1, 0.8),
		"weight": 0.8,
		"aim_time": 0.24, "aim_fov": 58.0,
		"equip_time": 0.45,
		"reload": "magazine", "reload_time": 2.9,
		"rear_sight": Vector3(-0.0033, 0.1056, -0.075),
		"front_sight": Vector3(-0.0035, 0.1045, -0.600),
		"eye_relief": 0.16,
		"muzzle": Vector3(-0.0035, 0.081, -0.615),
		"breech": Vector3(0.014, 0.080, -0.22),
		"flash": 0.75,
		"magazine_parts": ["mag_M1A1_Thompson_0"],
		# Like the MP 40, with the handle on the right. The model has it drawn back.
		"open_bolt": ["bolt_M1A1_Thompson_0"], "open_bolt_travel": 0.08, "open_bolt_modelled": 1.0,
		"cocking_hand": "right", "cocking_handle": Vector3(0.0210, 0.0815, -0.2445),
		"magazine_foot": Vector3(-0.003, -0.116, -0.284),
	},
	"mp40": {
		"hold": {
			"trigger": Vector3(0.0, 0.032, -0.129), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"support": Vector3(0.0, 0.034, -0.275), "support_yaw": 35.0, "support_roll": -12.0,
		},
		"mode": "auto",
		"rpm": 500.0,
		"magazine": 32, "reserve": 192,
		"damage": 34.0, "headshot": 2.5, "limb": 0.75,
		"spread_hip": 3.0, "spread_aim": 0.28,
		"recoil": Vector2(0.45, 0.28),
		"kick": Vector3(0.018, 0.9, 0.6),
		"weight": 0.75,
		"aim_time": 0.22, "aim_fov": 58.0,
		"equip_time": 0.45,
		"reload": "magazine", "reload_time": 2.9,
		"rear_sight": Vector3(0.0, 0.125, -0.214),
		"front_sight": Vector3(0.0, 0.13, -0.597),
		"eye_relief": 0.24,
		"muzzle": Vector3(0.0, 0.104, -0.635),
		"breech": Vector3(0.02, 0.108, -0.36),
		"flash": 0.7,
		"magazine_parts": ["defaultMaterial"],
		# It fires from an open bolt: back when ready, forward when empty, and
		# then drawn back by the handle on the left.
		"open_bolt": ["defaultMaterial2"], "open_bolt_travel": 0.12,
		"cocking_hand": "left", "cocking_handle": Vector3(-0.0235, 0.109, -0.2935),
		"magazine_foot": Vector3(-0.001, -0.135, -0.361),
	},
}
