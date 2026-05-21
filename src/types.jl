# types.jl - Input and result structs

"""
    FireCapacityInputs

All parameters for a fire flexural capacity calculation.

Cover convention: cover_bottom_mm is the concrete cover from the BOTTOM of the
concrete fill (= top of the deck rib) to the rebar centroid. This is the standard
way cover is specified for composite deck slabs (distance from the deck trough soffit).

Distance of rebar from fire surface = rib_height_mm + cover_bottom_mm.
"""
@kwdef struct FireCapacityInputs
    # Slab geometry
    b_mm::Float64         = 1000.0   # Design strip width (mm); default 1m unit width.
    h_mm::Float64         = 150.0    # Total slab depth (mm).
    rib_height_mm::Float64 = 38.0    # Deck rib height (mm). WH-38 default.

    # Concrete
    fc_room_MPa::Float64       = 30.0          # f'c at room temperature (MPa).
    aggregate_type::String     = "carbonate"   # ACI216 type: carbonate/siliceous/semi_lightweight.
    concrete_condition::String = "unstressed"  # ACI216 heating condition.

    # Rebar (sits in concrete fill above deck ribs, one bar per trough)
    # cover_bottom_mm: concrete cover from TOP of rib (deck trough soffit) to rebar centroid.
    # Default: 8mm bar at 152mm trough spacing (one per WH trough) = 331 mm2/m.
    cover_bottom_mm::Float64 = 30.0   # Cover from top of rib to rebar centroid (mm).
    bar_diam_mm::Float64     = 8.0    # Bar diameter (mm). Default: 8mm per SMI spec.
    As_r_mm2::Float64        = 331.0  # Rebar area per unit width (mm2/m).
                                      # 8mm bar @ 152mm pitch = pi/4*8^2/0.152 = 331 mm2/m.
    fy_r_room_MPa::Float64   = 500.0  # Rebar yield strength at room temp (MPa).

    # Deck steel (fire-exposed face)
    # PLACEHOLDER: deck loses nearly all strength at fire temperature; excluded from tension.
    As_p_mm2::Float64      = 245.0  # PLACEHOLDER deck area mm2/m for WH-38-152.
    fy_p_room_MPa::Float64 = 350.0  # PLACEHOLDER deck yield strength (MPa).

    # Fire parameters
    duration_min::Int  = 120    # Fire duration: 60, 90, 120, or 180 min.
    beta_1::Float64    = 0.85   # Whitney stress block factor.
                                # PLACEHOLDER: ACI 318: beta1 = 0.85 - 0.05*(fc-28)/7 for fc>28.

    # Prescriptive fire resistance check (Table 4.2 / Table 4.3.1.1)
    restrained::Bool              = false    # Restraint condition per ACI 216.1M-14 Table 4.3.1.
    equivalent_thickness_mm::Float64 = 0.0   # Equivalent slab thickness (mm) per Table 4.2.
                                             # For solid slabs: equals h_mm (Section 4.2.1).
                                             # For ribbed/undulating panels: per Section 4.2.4.
                                             # Set to 0.0 to use h_mm as default.
end

"""
    FireCapacityResult

Output of fire_moment_capacity. Contains temperatures, ACI 216.1M-14
strength-retention fractions, section analysis, and moment capacities.
"""
@kwdef struct FireCapacityResult
    # Moment capacities (kN*m per metre width)
    Mn_fire_kNm::Float64       # Fire-reduced nominal moment capacity.
    Mn_ambient_kNm::Float64    # Ambient nominal moment capacity.
    reduction_ratio::Float64   # Mn_fire / Mn_ambient.

    # Temperatures (degrees C)
    T_rebar_C::Float64             # At rebar centroid depth.
    T_deck_C::Float64              # At deck surface (fire-exposed face, 5mm depth).
    T_compression_zone_C::Float64  # At neutral axis depth (compression zone).

    # ACI 216.1M-14 strength-retention fractions
    fraction_rebar::Float64      # fy_fire / fy_room for rebar.
    fraction_deck::Float64       # fy_fire / fy_room for deck (informational only).
    fraction_concrete::Float64   # fc_fire / fc_room at compression zone.

    # Section analysis
    d_eff_mm::Float64                    # Effective depth = rebar distance from fire face (rib_height + cover_bottom).
    rebar_dist_from_fire_mm::Float64     # Distance from bottom fire face to rebar centroid.
    neutral_axis_depth_fire_mm::Float64  # c from top fibre under fire conditions.
    stress_block_depth_fire_mm::Float64  # a = beta1 * c under fire conditions.
    neutral_axis_depth_amb_mm::Float64   # c under ambient conditions (reference).

    # Prescriptive fire resistance (ACI 216.1M-14 Table 4.2 / Table 4.3.1.1)
    max_fire_rating_min::Union{Int,Nothing}  # Highest prescriptive fire rating achieved (min), or nothing.
    thickness_provided_mm::Float64           # Equivalent thickness used for Table 4.2 check.
    thickness_required_mm::Float64           # Minimum thickness from Table 4.2 for the fire duration.
    thickness_pass::Bool                     # true if provided >= required.
    cover_provided_mm::Float64               # Clear cover from fire face to rebar surface (mm).
    cover_required_mm::Float64               # Minimum cover from Table 4.3.1.1 for the fire duration.
    cover_pass::Bool                         # true if provided >= required.
    prescriptive_pass::Bool                  # true if both thickness and cover pass.
end
