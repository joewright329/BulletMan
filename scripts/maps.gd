extends RefCounted
## The map list. Pick one with --map=<id> on the command line (every player must
## use the same map until the menu offers a map choice).

const MAPS := {
	"desert": preload("res://scripts/desert_greybox.gd"),
	"underwater": preload("res://scripts/underwater_base.gd"),
	"space": preload("res://scripts/space_station.gd"),
	"rainforest": preload("res://scripts/rainforest_temple.gd"),
	"antarctica": preload("res://scripts/antarctica_outpost.gd"),
	"steel_mill": preload("res://scripts/steel_mill.gd"),
	"data_centre": preload("res://scripts/data_centre.gd"),
	"mine": preload("res://scripts/mine.gd"),
	"wet_market": preload("res://scripts/wet_market.gd"),
	"haunted_house": preload("res://scripts/haunted_house.gd"),
	"office": preload("res://scripts/office.gd"),
	"beach": preload("res://scripts/beach_lagoon.gd"),
	"casino": preload("res://scripts/casino.gd"),
}
const NAMES := {"desert": "Desert Ruins", "underwater": "Sunken Base", "space": "Orbital Station", "rainforest": "Jungle Temple", "antarctica": "Polar Outpost", "steel_mill": "Foundry", "data_centre": "Server Farm", "mine": "Deep Shaft", "wet_market": "Lantern Market", "haunted_house": "Hollow Manor", "office": "Head Office", "beach": "Sunny Lagoon", "casino": "High Roller"}
const DEFAULT := "desert"
const ZfightFix := preload("res://scripts/art/zfight_fix.gd")
const LightPass := preload("res://scripts/art/light_pass.gd")
const TrimKit := preload("res://scripts/art/trim_kit.gd")
const GroundCover := preload("res://scripts/art/ground_cover.gd")
const Weather := preload("res://scripts/art/weather.gd")
const MapLife := preload("res://scripts/art/map_life.gd")
const RoomEcho := preload("res://scripts/art/room_echo.gd")
const StepFx := preload("res://scripts/art/step_fx.gd")
const Breakables := preload("res://scripts/breakables.gd")
const GrenadeSpots := preload("res://scripts/grenade_spots.gd")
const EquipmentSpots := preload("res://scripts/equipment_spots.gd")
const Landmarks := preload("res://scripts/art/landmarks.gd")
const InteriorKit := preload("res://scripts/art/interior_kit.gd")
const CoverSpots := preload("res://scripts/cover_spots.gd")
const SoundLife := preload("res://scripts/art/sound_life.gd")
const SurfaceWear := preload("res://scripts/art/surface_wear.gd")
const LightAccents := preload("res://scripts/art/light_accents.gd")
const LightFix := preload("res://scripts/art/light_fix.gd")
const StoryProps := preload("res://scripts/art/story_props.gd")
const SetPieces := preload("res://scripts/art/set_pieces.gd")
const StaticBatch := preload("res://scripts/art/static_batch.gd")
const SetDressing := preload("res://scripts/art/set_dressing.gd")
const RampKit := preload("res://scripts/art/ramp_kit.gd")
const Screens := preload("res://scripts/art/screens.gd")


static func chosen() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map=") and MAPS.has(a.substr(6)):
			return a.substr(6)
	return DEFAULT


static func build(id: String) -> Node3D:
	preload("res://scripts/loadout.gd").map_id = id if MAPS.has(id) else DEFAULT   # each map's own weapons
	var m: Node3D = (MAPS.get(id, MAPS[DEFAULT]) as GDScript).new()
	LightPass.attach(m, id if MAPS.has(id) else DEFAULT)   # reflections, bloom, exposure, gun fill
	TrimKit.attach(m, id if MAPS.has(id) else DEFAULT)     # skirting, mouldings, posts, caps, pipes
	GroundCover.attach(m, id if MAPS.has(id) else DEFAULT) # grass, scrub, weeds, pebbles outdoors
	Landmarks.attach(m, id if MAPS.has(id) else DEFAULT)   # one big set piece per map
	InteriorKit.attach(m, id if MAPS.has(id) else DEFAULT) # ribs, door frames, beams, consoles indoors
	Weather.attach(m, id if MAPS.has(id) else DEFAULT)     # dust storms, blizzards, rain, power dips
	MapLife.attach(m, id if MAPS.has(id) else DEFAULT)     # birds, dust, steam, flicker, swaying grass
	RoomEcho.attach(m)                                     # gunfire rings to fit the room
	SoundLife.attach(m, id if MAPS.has(id) else DEFAULT)   # random distant sounds, water and machine loops
	SurfaceWear.attach(m, id if MAPS.has(id) else DEFAULT) # worn box edges, rough rock, per-box shades
	LightAccents.attach(m, id if MAPS.has(id) else DEFAULT) # second light colours on one-colour maps
	LightFix.attach(m, id if MAPS.has(id) else DEFAULT)    # fill lamps in dark pockets, softer lamp halos in fog
	StoryProps.attach(m, id if MAPS.has(id) else DEFAULT)  # tracks, wrecks and left-behind things that tell a story
	SetPieces.attach(m, id if MAPS.has(id) else DEFAULT)   # moving things beyond the walls: supply ship, submarine, gulls
	SetDressing.attach(m, id if MAPS.has(id) else DEFAULT) # second Meshy prop layer on the weakest maps
	RampKit.attach(m, id if MAPS.has(id) else DEFAULT)     # side beams, lips and treads on ramps and ledges
	Screens.attach(m, id if MAPS.has(id) else DEFAULT)     # pictures on blank monitors, housings on bare glow strips
	var detail := "res://scripts/art/detail/%s.gd" % (id if MAPS.has(id) else DEFAULT)
	if ResourceLoader.exists(detail):
		load(detail).attach(m)                             # small fixes that belong to one map only
	StepFx.attach(m, id if MAPS.has(id) else DEFAULT)      # dust puffs underfoot, water splashes
	EquipmentSpots.attach(m, id if MAPS.has(id) else DEFAULT)  # Halo 3 style equipment pickups
	GrenadeSpots.attach(m, id if MAPS.has(id) else DEFAULT)    # Frag + one second kind, fixed spots
	Breakables.attach(m, id if MAPS.has(id) else DEFAULT)  # explosive barrels and breakable glass
	CoverSpots.attach(m, id if MAPS.has(id) else DEFAULT)  # extra cover across the long sightlines (big open maps)
	ZfightFix.attach(m)                                    # boxes sharing a face: no flicker
	StaticBatch.attach(m)                                  # still blocks drawn together (speed)
	return m
