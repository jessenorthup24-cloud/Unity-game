# Which items of the Ultimate low-poly pack the island uses, by zone file and item number.
# kind: tree | bush | grass | rock | prop | building | vehicle  (drives wind sway and colliders)
# The pack itself is licensed and never committed; only this list of names is.
PICKS = {
    # ---------------------------------------------------------------- forest & meadow (zone 20)
    "oak_a": (20, "018", "tree"), "oak_b": (20, "008", "tree"), "oak_c": (20, "024", "tree"),
    "oak_d": (20, "007", "tree"), "oak_e": (20, "006", "tree"), "poplar": (20, "026", "tree"),
    "apple": (20, "019", "tree"), "birch": (20, "033", "tree"),
    "pine_a": (20, "005", "tree"), "pine_b": (20, "001", "tree"), "pine_c": (20, "003", "tree"),
    "pine_d": (20, "004", "tree"), "pine_e": (20, "021", "tree"),
    "dead_a": (20, "010", "tree"), "dead_b": (20, "035", "tree"), "dead_c": (20, "038", "tree"),
    "bush_a": (20, "079", "bush"), "bush_b": (20, "080", "bush"), "bush_c": (20, "061", "bush"),
    "hedge": (20, "090", "bush"),
    "stump_a": (20, "071", "prop"), "stump_b": (20, "072", "prop"),
    "log_a": (20, "070", "prop"), "log_b": (20, "050", "prop"), "log_c": (20, "060", "prop"),
    "grass_a": (20, "077", "grass"), "grass_b": (20, "076", "grass"), "grass_c": (20, "078", "grass"),
    "grass_d": (20, "074", "grass"), "grass_e": (20, "075", "grass"),
    "fence_rail": (20, "085", "prop"), "signpost": (20, "088", "prop"), "log_bench": (20, "089", "prop"),
    # ---------------------------------------------------------------- autumn & camp (zone 21)
    "fall_a": (21, "013", "tree"), "fall_b": (21, "012", "tree"), "fall_c": (21, "022", "tree"),
    "fall_pine_a": (21, "008", "tree"), "fall_pine_b": (21, "009", "tree"), "fall_bush": (21, "053", "bush"),
    "fall_grass_a": (21, "049", "grass"), "fall_grass_b": (21, "051", "grass"), "fall_grass_c": (21, "048", "grass"),
    "mushroom_a": (21, "057", "grass"), "mushroom_b": (21, "064", "grass"),
    "campfire": (21, "062", "prop"), "firepit": (21, "061", "prop"),
    "tent_a": (21, "031", "building"), "tent_b": (21, "033", "building"), "tent_c": (21, "030", "building"),
    "camp_chair": (21, "041", "prop"), "lantern": (21, "063", "prop"), "sleeping_bag": (21, "035", "prop"),
    "rock_gray_a": (21, "001", "rock"), "rock_gray_b": (21, "002", "rock"), "rock_brown_a": (21, "043", "rock"),
    "rock_brown_b": (21, "038", "rock"),
    # ---------------------------------------------------------------- desert & coast (zone 2)
    "palm_a": (2, "003", "tree"), "palm_b": (2, "004", "tree"), "palm_c": (2, "005", "tree"),
    "palm_d": (2, "007", "tree"), "palm_tall": (2, "002", "tree"),
    "cactus_a": (2, "018", "tree"), "cactus_b": (2, "036", "tree"), "cactus_c": (2, "025", "tree"),
    "cactus_d": (2, "020", "bush"), "cactus_e": (2, "019", "tree"),
    "agave": (2, "015", "bush"), "desert_shrub": (2, "008", "bush"), "desert_shrub_b": (2, "009", "bush"),
    "desert_dead": (2, "001", "tree"),
    "sand_rock_a": (2, "039", "rock"), "sand_rock_b": (2, "048", "rock"), "sand_rock_c": (2, "040", "rock"),
    "sand_rock_d": (2, "047", "rock"), "sand_rock_e": (2, "049", "rock"), "sand_rock_f": (2, "060", "rock"),
    "sand_rock_g": (2, "061", "rock"), "sand_slab": (2, "056", "rock"), "pebble_a": (2, "062", "rock"),
    "pebble_b": (2, "063", "rock"), "pebble_c": (2, "058", "rock"),
    "crystal_a": (2, "011", "prop"), "crystal_b": (2, "012", "prop"),
    "coral": (2, "030", "prop"), "anchor": (2, "037", "prop"), "beach_shelter": (2, "083", "building"),
    # ---------------------------------------------------------------- snow (zone 3)
    "snow_oak_a": (3, "012", "tree"), "snow_oak_b": (3, "021", "tree"), "snow_oak_c": (3, "013", "tree"),
    "snow_pine_a": (3, "004", "tree"), "snow_pine_b": (3, "005", "tree"), "snow_pine_c": (3, "008", "tree"),
    "snow_pine_d": (3, "015", "tree"), "snow_pine_e": (3, "017", "tree"),
    "snowman": (3, "059", "prop"), "xmas_tree": (3, "058", "prop"), "igloo": (3, "031", "building"),
    "sled": (3, "030", "prop"), "log_pile": (3, "029", "prop"), "snow_stump": (3, "028", "prop"),
    "snow_grass_a": (3, "056", "grass"), "snow_grass_b": (3, "055", "grass"),
    "snow_rock_a": (3, "038", "rock"), "snow_rock_b": (3, "037", "rock"), "snow_rock_c": (3, "034", "rock"),
    "snow_rock_d": (3, "040", "rock"), "snow_bush": (3, "026", "bush"),
    "ice_spike_a": (3, "044", "prop"), "ice_spike_b": (3, "045", "prop"), "ice_crystal": (3, "043", "prop"),
    # ---------------------------------------------------------------- farm (zone 19)
    "farmhouse_a": (19, "002", "building"), "farmhouse_b": (19, "003", "building"), "barn": (19, "017", "building"),
    "silo": (19, "018", "building"), "scarecrow": (19, "026", "prop"), "hay_roll": (19, "019", "prop"),
    "hay_stack": (19, "020", "prop"), "corn": (19, "032", "grass"), "wheat": (19, "038", "grass"),
    "sunflower": (19, "030", "grass"), "rose_bush": (19, "033", "bush"), "flowers_red": (19, "029", "grass"),
    "cabbage": (19, "039", "grass"), "picket_fence": (19, "008", "prop"), "picket_gate": (19, "009", "prop"),
    "wood_pile": (19, "024", "prop"), "soil_patch": (19, "028", "prop"), "bucket": (19, "034", "prop"),
    # ---------------------------------------------------------------- old west (zone 29)
    "saloon": (29, "010", "building"), "general_store": (29, "005", "building"), "chapel": (29, "003", "building"),
    "red_house": (29, "021", "building"), "sheriff": (29, "022", "building"), "water_tower": (29, "020", "building"),
    "windpump": (29, "040", "building"), "wagon": (29, "032", "vehicle"), "wagon_wheel": (29, "039", "prop"),
    "barrel": (29, "043", "prop"), "wheelbarrow": (29, "046", "prop"), "power_pole": (29, "042", "prop"),
    "rail_track": (29, "035", "prop"), "locomotive": (29, "016", "vehicle"), "coal_car": (29, "012", "vehicle"), "passenger_car": (29, "015", "vehicle"),
    "tumbleweed": (29, "049", "grass"), "hitching_post": (29, "027", "prop"), "canoe": (29, "026", "prop"),
    # ---------------------------------------------------------------- town (zone 7)
    "house_a": (7, "125", "building"), "house_b": (7, "119", "building"), "house_c": (7, "174", "building"),
    "house_d": (7, "072", "building"), "house_e": (7, "050", "building"), "house_f": (7, "018", "building"),
    "house_g": (7, "053", "building"), "house_h": (7, "016", "building"), "house_i": (7, "105", "building"),
    "townhouse_a": (7, "120", "building"), "log_cabin": (7, "100", "building"),
    "cafe": (7, "133", "building"), "restaurant": (7, "168", "building"), "police": (7, "145", "building"),
    "gas_station": (7, "137", "building"), "warehouse": (7, "029", "building"),
    "shipwreck_a": (7, "076", "building"), "shipwreck_b": (7, "039", "building"),
    # ---------------------------------------------------------------- vehicles (zone 10)
    "p_jeep": (10, "132", "vehicle"), "p_tow": (10, "131", "vehicle"), "p_rv": (10, "066", "vehicle"),
    "p_schoolbus": (10, "084", "vehicle"), "p_firetruck": (10, "133", "vehicle"), "p_flatbed": (10, "056", "vehicle"),
    "p_mixer": (10, "117", "vehicle"), "p_motorbike": (10, "157", "vehicle"), "seaplane": (10, "123", "vehicle"),
    "yacht": (10, "033", "vehicle"), "cargo_ship": (10, "012", "vehicle"),
    # ---------------------------------------------------------------- beach (zone 24)
    "lifeguard": (24, "010", "building"), "umbrella_a": (24, "028", "prop"), "umbrella_b": (24, "027", "prop"),
    "deck_chair": (24, "004", "prop"), "towel": (24, "003", "prop"), "beach_hut": (24, "005", "building"),
    "surfboard_a": (24, "022", "prop"), "surfboard_b": (24, "011", "prop"), "float_flamingo": (24, "006", "prop"),
    "float_swan": (24, "007", "prop"), "sandcastle": (24, "019", "prop"), "lifebuoy": (24, "024", "prop"),
    "beach_ball": (24, "026", "prop"),
    # ---------------------------------------------------------------- sport & ski (zone 25)
    "lift_pylon": (25, "010", "building"), "lift_chair": (25, "011", "prop"), "slalom_flag": (25, "019", "prop"),
    "hoop": (25, "020", "prop"), "goal": (25, "008", "prop"),
    # ---------------------------------------------------------------- funfair (zone 9)
    "ferris_wheel": (9, "009", "building"), "drop_tower": (9, "007", "building"), "carousel": (9, "013", "building"),
    "circus_tent": (9, "012", "building"), "coaster": (9, "001", "building"), "ticket_booth": (9, "023", "building"),
    "stall_shirts": (9, "035", "building"), "stall_candy": (9, "036", "building"), "stall_shake": (9, "038", "building"),
    "stall_pizza": (9, "037", "building"), "stall_icecream": (9, "039", "building"), "burger_stand": (9, "032", "building"),
    "cart_popcorn": (9, "025", "prop"), "cart_blue": (9, "029", "prop"), "cart_red": (9, "024", "prop"),
    # ---------------------------------------------------------------- misc
    "pylon": (17, "015", "building"), "street_light": (17, "036", "prop"), "balloon": (28, "001", "building"),
}

ZONE_FILE = "Zone_ ({}).blend"

# Items modeled standing on something (the log cabin's floor sits a metre up on a deck): lower them
# by this much so their real base meets the ground; stray posts below go underground.
SINK = {"log_cabin": 1.0}
# Color multipliers (linear) for items whose palette reads wrong on the island: the pack's
# "gray" boulders are near white and looked like lumps of snow on the grass.
TINT = {"rock_gray_a": (0.2, 0.2, 0.215), "rock_gray_b": (0.2, 0.2, 0.215)}
