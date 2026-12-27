class_name WeaponStats
## How each weapon shoots, handles and reloads. Keyed by the weapon's asset
## folder. All points are in the weapon pivot's space (metres; barrel along -Z,
## +Y up, +X right), measured on the models.

##
## "hold" is where the hands go (weapon_hold_modifier.gd): the trigger; the
## right hand's turn around it (degrees) and shift; how far our bolt and
## magazine are from the ones the clips were made for; the point under the
## fore-end where the left palm rests, how far its fingers point forward
## (yaw) and the palm's tilt (roll).

const STATS := {
	"kar98k": {
		"hold": {
			"trigger": Vector3(-0.0105, 0.0, -0.0775), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"right_away": Vector3(0.0, -0.03, -0.10), "left_away": Vector3.ZERO,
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
		"reload": "clip", "reload_time": 3.0, "clip_rounds": Vector2i(1, 5),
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
	},
	"m1_garand": {
		"hold": {
			"trigger": Vector3(-0.0069, -0.01, -0.065), "right_pitch": 0.0, "right_shift": Vector3.ZERO,
			"right_away": Vector3(0.0, -0.02, -0.12), "left_away": Vector3.ZERO,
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
		"reload": "clip", "reload_time": 2.5, "clip_rounds": Vector2i(2, 4),
		"empty_sound": "garand_ping",
		"rear_sight": Vector3(-0.0069, 0.096, -0.085),
		"front_sight": Vector3(-0.0069, 0.096, -0.788),
		"eye_relief": 0.12,
		"muzzle": Vector3(-0.0069, 0.072, -0.835),
		"breech": Vector3(-0.0069, 0.078, -0.165),
		"flash": 1.0,
	},
	"thompson_m1a1": {
		"hold": {
			"trigger": Vector3(0.0, 0.024, -0.234), "right_pitch": 28.0, "right_shift": Vector3.ZERO,
			"right_away": Vector3.ZERO, "left_away": Vector3(0.0, -0.055, 0.0),
			"support": Vector3(0.0, 0.034, -0.44), "support_yaw": 35.0, "support_roll": -12.0,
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
		"reload": "magazine", "reload_time": 2.7,
		"rear_sight": Vector3(0.0, 0.104, -0.08),
		"front_sight": Vector3(0.0, 0.113, -0.598),
		"eye_relief": 0.16,
		"muzzle": Vector3(0.0, 0.086, -0.62),
		"breech": Vector3(0.012, 0.075, -0.2),
		"flash": 0.75,
		# The magazine is part of one mesh; this box picks its triangles out.
		"magazine_box": AABB(Vector3(-0.05, -0.12, -0.3165), Vector3(0.1, 0.205, 0.04)),
	},
	"mp40": {
		"hold": {
			"trigger": Vector3(0.0, 0.032, -0.129), "right_pitch": 28.0, "right_shift": Vector3.ZERO,
			"right_away": Vector3.ZERO, "left_away": Vector3(0.0, -0.06, -0.17),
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
		"reload": "magazine", "reload_time": 2.7,
		"rear_sight": Vector3(0.0, 0.125, -0.214),
		"front_sight": Vector3(0.0, 0.13, -0.597),
		"eye_relief": 0.24,
		"muzzle": Vector3(0.0, 0.104, -0.635),
		"breech": Vector3(0.02, 0.108, -0.36),
		"flash": 0.7,
		"magazine_parts": ["defaultMaterial"],
	},
}
