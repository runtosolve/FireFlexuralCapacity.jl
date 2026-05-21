# constants.jl - Lookup tables for mesh and deck properties

# -----------------------------------------------------------------------
# Mesh type lookup  (BS 4483 / AS/NZS 4671 welded fabric)
# Name = nominal area mm2/m; bars at 200mm centres both ways.
# fy = 500 MPa is standard for deformed welded fabric.
# PLACEHOLDER: verify against project specification or supplier data.
# -----------------------------------------------------------------------
const MESH_PROPERTIES = Dict{String,NamedTuple}(
    "A142" => (diam_mm = 6.0,  area_mm2_per_m = 142.0, fy_MPa = 500.0),
    "A193" => (diam_mm = 7.0,  area_mm2_per_m = 193.0, fy_MPa = 500.0),
    "A252" => (diam_mm = 8.0,  area_mm2_per_m = 252.0, fy_MPa = 500.0),
    "A393" => (diam_mm = 10.0, area_mm2_per_m = 393.0, fy_MPa = 500.0),
)

# -----------------------------------------------------------------------
# Deck steel properties per profile
# PLACEHOLDER: verify from SteelDeckAPI.jl or manufacturer data sheets.
# -----------------------------------------------------------------------
const DECK_PROPERTIES = Dict{String,NamedTuple}(
    "WH"  => (area_mm2_per_m = 245.0, fy_MPa = 350.0),  # PLACEHOLDER WH-38-152
    "2WH" => (area_mm2_per_m = 290.0, fy_MPa = 350.0),  # PLACEHOLDER 2WH-36
    "3WH" => (area_mm2_per_m = 320.0, fy_MPa = 350.0),  # PLACEHOLDER 3WH-36
)

# SMI form concrete type string -> ACI216 aggregate_type
# PLACEHOLDER: default "normalweight" -> "carbonate". Override with "siliceous" if needed.
const CONCRETE_TYPE_MAP = Dict{String,String}(
    "normal"       => "carbonate",
    "normalweight" => "carbonate",
    "lightweight"  => "semi_lightweight",
)

# Minimum depth used for ACI216 temperature lookup at deck surface.
# ACI216 data starts at 5mm; deck steel is essentially at fire-exposed surface.
const DECK_DEPTH_FROM_FIRE_MM = 5.0

# ACI216 aggregate type string -> Symbol mapping for fire_resistance_rating().
# Temperature/strength functions use strings; prescriptive table functions use Symbols.
const AGGREGATE_TYPE_SYMBOL = Dict{String,Symbol}(
    "carbonate"        => :carbonate,
    "siliceous"        => :siliceous,
    "semi_lightweight"  => :semi_lightweight,
)
