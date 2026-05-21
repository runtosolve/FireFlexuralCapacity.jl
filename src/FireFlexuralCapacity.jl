# FireFlexuralCapacity.jl
# Composite slab flexural capacity under fire exposure.
# Depends on ACI216.jl for temperature and strength-reduction data.
# Fire geometry: fire from below. cover_top_mm is from the TOP (cold) face.

module FireFlexuralCapacity

using ACI216
using Printf

include("constants.jl")
include("types.jl")
include("capacity.jl")
include("output.jl")
include("svg.jl")
include("steeldeck_integration.jl")

export FireCapacityInputs, FireCapacityResult
export MESH_PROPERTIES, DECK_PROPERTIES
export fire_moment_capacity
export print_fire_capacity_summary
export generate_svg
export fire_inputs_from_deck, equivalent_thickness_ribbed

end
