# capacity.jl - Whitney stress block fire capacity calculation

"""
    fire_moment_capacity(inputs::FireCapacityInputs) -> FireCapacityResult

Calculate composite slab flexural capacity at the specified fire duration.

Method:
  1. Rebar depth from fire = h_mm - cover_top_mm.
  2. ACI216.temperature_within_slab for rebar, deck, and compression-zone depths.
  3. ACI216.steel_strength_reduction / concrete_strength_reduction.
  4. Whitney stress block for ambient and fire conditions.

Deck contribution is excluded from fire capacity: at 120 min the deck reaches
near-fire temperature and retains < 10% of ambient strength. Only the top
rebar provides the tension force.
"""
function fire_moment_capacity(inputs::FireCapacityInputs)::FireCapacityResult

    # 1. Effective depth and rebar position
    # Rebar sits in concrete fill above the deck ribs.
    # Distance from fire face = rib height + cover from top of rib.
    d_eff      = inputs.rib_height_mm + inputs.cover_bottom_mm
    rebar_dist = d_eff

    5.0 <= rebar_dist <= 180.0 || throw(ArgumentError(
        "Rebar distance from fire = $(rebar_dist) mm is outside ACI216 range [5,180] mm. " *
        "Check rib_height_mm=$(inputs.rib_height_mm) and cover_bottom_mm=$(inputs.cover_bottom_mm)."
    ))

    # 2. Temperatures from ACI216 digitised curves
    T_rebar_F = ACI216.temperature_within_slab(
        Float64(inputs.duration_min), rebar_dist, inputs.aggregate_type
    )
    T_deck_F = ACI216.temperature_within_slab(
        Float64(inputs.duration_min), DECK_DEPTH_FROM_FIRE_MM, inputs.aggregate_type
    )

    # Compression zone: estimate neutral axis from ambient analysis for depth lookup.
    # Neutral axis is close to the top (cold face); distance from fire = h - c_ambient.
    c_ambient = (inputs.As_r_mm2 * inputs.fy_r_room_MPa) /
                (0.85 * inputs.fc_room_MPa * inputs.beta_1 * inputs.b_mm)
    c_dist_from_fire = clamp(inputs.h_mm - c_ambient, 5.0, 180.0)

    T_comp_F = ACI216.temperature_within_slab(
        Float64(inputs.duration_min), c_dist_from_fire, inputs.aggregate_type
    )

    # 3. Convert to Celsius
    T_rebar_C = ACI216.F_to_C(T_rebar_F)
    T_deck_C  = ACI216.F_to_C(T_deck_F)
    T_comp_C  = ACI216.F_to_C(T_comp_F)

    # 4. Strength fractions from ACI216
    frac_rebar    = ACI216.steel_strength_reduction(T_rebar_F)
    frac_deck     = ACI216.steel_strength_reduction(T_deck_F)
    frac_concrete = ACI216.concrete_strength_reduction(
        T_comp_F, inputs.aggregate_type, inputs.concrete_condition
    )

    # 5. Fire-reduced properties
    fy_r_fire = inputs.fy_r_room_MPa * frac_rebar
    fc_fire   = inputs.fc_room_MPa   * frac_concrete

    # 6. Whitney stress block -- FIRE
    c_fire = (inputs.As_r_mm2 * fy_r_fire) /
             (0.85 * fc_fire * inputs.beta_1 * inputs.b_mm)
    a_fire = inputs.beta_1 * c_fire
    Mn_fire = (inputs.As_r_mm2 * fy_r_fire * (d_eff - a_fire / 2.0)) / 1e6

    # 7. Whitney stress block -- AMBIENT
    a_amb  = inputs.beta_1 * c_ambient
    Mn_amb = (inputs.As_r_mm2 * inputs.fy_r_room_MPa * (d_eff - a_amb / 2.0)) / 1e6

    ratio = Mn_amb > 0.0 ? Mn_fire / Mn_amb : 0.0

    # 8. Prescriptive fire resistance check (Table 4.2 / Table 4.3.1.1)
    t_equiv = inputs.equivalent_thickness_mm > 0.0 ? inputs.equivalent_thickness_mm : inputs.h_mm
    clear_cover = rebar_dist - inputs.bar_diam_mm / 2.0  # distance to nearest rebar surface
    agg_sym = AGGREGATE_TYPE_SYMBOL[inputs.aggregate_type]

    fire_res = ACI216.fire_resistance_rating(
        agg_sym, inputs.restrained, t_equiv, clear_cover;
        ratings = [inputs.duration_min],
    )
    rating_result = fire_res.ratings[1]

    max_rating = ACI216.maximum_fire_rating(
        agg_sym, inputs.restrained, t_equiv, clear_cover,
    )

    return FireCapacityResult(
        Mn_fire_kNm                  = Mn_fire,
        Mn_ambient_kNm               = Mn_amb,
        reduction_ratio              = ratio,
        T_rebar_C                    = T_rebar_C,
        T_deck_C                     = T_deck_C,
        T_compression_zone_C         = T_comp_C,
        fraction_rebar               = frac_rebar,
        fraction_deck                = frac_deck,
        fraction_concrete            = frac_concrete,
        d_eff_mm                     = d_eff,
        rebar_dist_from_fire_mm      = rebar_dist,
        neutral_axis_depth_fire_mm   = c_fire,
        stress_block_depth_fire_mm   = a_fire,
        neutral_axis_depth_amb_mm    = c_ambient,
        max_fire_rating_min          = max_rating,
        thickness_provided_mm        = t_equiv,
        thickness_required_mm        = rating_result.required_thickness_mm,
        thickness_pass               = rating_result.thickness_pass,
        cover_provided_mm            = clear_cover,
        cover_required_mm            = rating_result.required_cover_mm,
        cover_pass                   = rating_result.cover_pass,
        prescriptive_pass            = rating_result.overall_pass,
    )
end
