# steeldeck_integration.jl - Convert SteelDeck.jl outputs to FireCapacityInputs
#
# Accepts raw numeric values from SteelDeck.jl (imperial units) and converts
# to metric FireCapacityInputs. No dependency on SteelDeck.jl required.
#
# Equivalent thickness for ribbed panels calculated per ACI 216.1M-14 Section 4.2.4.

# Unit conversion constants
const IN_TO_MM = 25.4
const KSI_TO_MPA = 6.89476
const IN2_PER_FT_TO_MM2_PER_M = IN_TO_MM^2 / 0.3048  # in2/ft -> mm2/m

"""
    equivalent_thickness_ribbed(h_mm, dd_mm, rib_pitch_mm, rib_width_mm)

Calculate equivalent slab thickness for ribbed/undulating panels per
ACI 216.1M-14 Section 4.2.4.

# Arguments
- `h_mm`          — Total slab depth (mm).
- `dd_mm`         — Deck rib height (mm).
- `rib_pitch_mm`  — Center-to-center rib spacing, s (mm).
- `rib_width_mm`  — Average rib width, Wr (mm).

# Returns
Equivalent thickness t_e (mm).

# Method
- `t_min` = h - dd (concrete above ribs).
- Net cross-sectional area per unit width accounts for the concrete in the ribs.
- Three cases per Section 4.2.4:
  - 4.2.4.1: s > 4·t_min → t_e = t_min (ribs too far apart to count).
  - 4.2.4.2: s ≤ 2·t_min → t_e = net area / panel width (capped at 2·t_min).
  - 4.2.4.3: 2·t_min < s ≤ 4·t_min → linear interpolation via Eq. (4.2.4.3).
"""
function equivalent_thickness_ribbed(h_mm::Real, dd_mm::Real, rib_pitch_mm::Real, rib_width_mm::Real)

    t_min = h_mm - dd_mm  # concrete thickness above ribs
    s = rib_pitch_mm       # center-to-center rib spacing

    # Net cross-sectional area per one rib pitch:
    # = (flat portion × t_min) + (rib portion × full depth)
    # Flat portion width = s - rib_width
    flat_width = s - rib_width_mm
    A_net_per_pitch = flat_width * t_min + rib_width_mm * h_mm

    # t_e per 4.2.4.2: net area / panel width, capped at 2·t_min
    t_e2 = min(A_net_per_pitch / s, 2.0 * t_min)

    if s > 4.0 * t_min
        # 4.2.4.1 — ribs spaced far apart, ignore them
        return t_min
    elseif s <= 2.0 * t_min
        # 4.2.4.2 — ribs close together, use net area approach
        return t_e2
    else
        # 4.2.4.3 — interpolation: t_e = t_min + [(4·t_min/s) - 1] × (t_e2 - t_min)
        return t_min + (4.0 * t_min / s - 1.0) * (t_e2 - t_min)
    end
end


"""
    fire_inputs_from_deck(; dd_in, h_in, Fy_ksi, As_in2_per_ft,
                            rib_pitch_in, rib_width_in, kwargs...)

Build a `FireCapacityInputs` from SteelDeck.jl outputs (imperial) plus rebar
parameters (metric).

# Deck parameters (imperial, from SteelDeck.jl)
- `dd_in`            — Deck rib height (in). SteelDeck: `inputs.dd`.
- `h_in`             — Total slab depth (in). SteelDeck: `inputs.h`.
- `Fy_ksi`           — Deck steel yield strength (ksi). SteelDeck: `inputs.Fy`.
- `As_in2_per_ft`    — Deck steel area per foot width (in²/ft). SteelDeck: `outputs.As`.
- `rib_pitch_in`     — Center-to-center rib spacing (in). SteelDeck: `outputs.Cs`.
- `rib_width_in`     — Average rib width (in). SteelDeck: `outputs.Wr`.

# Rebar parameters (metric, user-specified)
- `cover_bottom_mm`  — Cover from top of rib to rebar centroid (mm). Default: 30.0.
- `bar_diam_mm`      — Rebar diameter (mm). Default: 8.0.
- `As_r_mm2`         — Rebar area per metre width (mm²/m). Default: 331.0.
- `fy_r_room_MPa`    — Rebar yield strength (MPa). Default: 500.0.

# Concrete & fire parameters
- `fc_room_MPa`       — f'c at room temperature (MPa). Default: 30.0.
- `aggregate_type`    — ACI216 type. Default: "carbonate".
- `concrete_condition` — ACI216 heating condition. Default: "unstressed".
- `duration_min`      — Fire duration (min). Default: 120.
- `restrained`        — Restraint condition. Default: false.
- `beta_1`            — Whitney stress block factor. Default: 0.85.

# Returns
`FireCapacityInputs` with converted deck geometry, calculated equivalent thickness,
and all parameters ready for `fire_moment_capacity`.
"""
function fire_inputs_from_deck(;
    # Deck geometry (imperial, from SteelDeck.jl)
    dd_in::Real,
    h_in::Real,
    Fy_ksi::Real,
    As_in2_per_ft::Real,
    rib_pitch_in::Real,
    rib_width_in::Real,
    # Rebar (metric)
    cover_bottom_mm::Real  = 30.0,
    bar_diam_mm::Real      = 8.0,
    As_r_mm2::Real         = 331.0,
    fy_r_room_MPa::Real    = 500.0,
    # Concrete & fire
    fc_room_MPa::Real       = 30.0,
    aggregate_type::String  = "carbonate",
    concrete_condition::String = "unstressed",
    duration_min::Int       = 120,
    restrained::Bool        = false,
    beta_1::Real            = 0.85,
)

    # Convert deck geometry to metric
    dd_mm         = dd_in * IN_TO_MM
    h_mm          = h_in * IN_TO_MM
    fy_p_MPa      = Fy_ksi * KSI_TO_MPA
    As_p_mm2      = As_in2_per_ft * IN2_PER_FT_TO_MM2_PER_M
    rib_pitch_mm  = rib_pitch_in * IN_TO_MM
    rib_width_mm  = rib_width_in * IN_TO_MM

    # Calculate equivalent thickness per ACI 216.1M-14 Section 4.2.4
    t_e = equivalent_thickness_ribbed(h_mm, dd_mm, rib_pitch_mm, rib_width_mm)

    return FireCapacityInputs(
        b_mm                   = 1000.0,
        h_mm                   = h_mm,
        rib_height_mm          = dd_mm,
        fc_room_MPa            = Float64(fc_room_MPa),
        aggregate_type         = aggregate_type,
        concrete_condition     = concrete_condition,
        cover_bottom_mm        = Float64(cover_bottom_mm),
        bar_diam_mm            = Float64(bar_diam_mm),
        As_r_mm2               = Float64(As_r_mm2),
        fy_r_room_MPa          = Float64(fy_r_room_MPa),
        As_p_mm2               = As_p_mm2,
        fy_p_room_MPa          = fy_p_MPa,
        duration_min           = duration_min,
        beta_1                 = Float64(beta_1),
        restrained             = restrained,
        equivalent_thickness_mm = t_e,
    )
end
