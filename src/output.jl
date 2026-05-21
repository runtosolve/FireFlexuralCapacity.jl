# output.jl - Console summary printer

"""
    print_fire_capacity_summary(inputs, result)

Formatted console report of fire capacity calculation.
"""
function print_fire_capacity_summary(inputs::FireCapacityInputs, result::FireCapacityResult)
    println("\n", "="^72)
    println(" FIRE FLEXURAL CAPACITY  --  ACI 216.1M-14 + Whitney Stress Block")
    println("="^72)
    @printf " %-38s %8.1f mm\n"   "Slab depth h:"                inputs.h_mm
    @printf " %-38s %8.1f mm\n"   "Rib height:"                  inputs.rib_height_mm
    @printf " %-38s %8.1f mm\n"   "Cover from rib top:"          inputs.cover_bottom_mm
    @printf " %-38s %8.1f mm\n"   "Rebar dist from fire (d):"    result.d_eff_mm
    @printf " %-38s %8.1f mm2/m\n" "Rebar area As:"              inputs.As_r_mm2
    @printf " %-38s %8.0f MPa\n"  "Rebar fy (room temp):"        inputs.fy_r_room_MPa
    @printf " %-38s %8.1f MPa (%s)\n" "Concrete fc (room temp):" inputs.fc_room_MPa inputs.aggregate_type
    @printf " %-38s %8d min\n"    "Fire duration:"               inputs.duration_min
    @printf " %-38s %8.2f\n"      "Stress block factor b1:"      inputs.beta_1

    println("-"^72)
    println(" TEMPERATURES  (ACI 216.1M-14 digitised figures)")
    @printf " %-38s %8.1f degC\n" "  Rebar ($(result.d_eff_mm) mm from fire):" result.T_rebar_C
    @printf " %-38s %8.1f degC\n" "  Compression zone (near top):"  result.T_compression_zone_C
    @printf " %-38s %8.1f degC\n" "  Deck surface (5 mm from fire):" result.T_deck_C

    println("-"^72)
    println(" STRENGTH RETENTION FRACTIONS  (ACI 216.1M-14 figures)")
    @printf " %-38s %8.4f\n"  "  Rebar  fy(T)/fy0:"       result.fraction_rebar
    @printf " %-38s %8.4f\n"  "  Concrete  fc(T)/fc0:"    result.fraction_concrete
    @printf " %-38s %8.4f  <- excluded from capacity\n"  "  Deck  fy(T)/fy0:" result.fraction_deck

    println("-"^72)
    println(" SECTION ANALYSIS")
    @printf " %-38s %8.2f mm\n"  "  Effective depth d:"           result.d_eff_mm
    @printf " %-38s %8.2f mm  (ambient)\n" "  Neutral axis c:"    result.neutral_axis_depth_amb_mm
    @printf " %-38s %8.2f mm  (fire)\n"    "  Neutral axis c:"    result.neutral_axis_depth_fire_mm
    @printf " %-38s %8.2f mm  (fire)\n"    "  Stress block a:"    result.stress_block_depth_fire_mm

    println("-"^72)
    println(" MOMENT CAPACITY")
    @printf " %-38s %8.2f kN*m/m\n"  "  Ambient Mn:"  result.Mn_ambient_kNm
    @printf " %-38s %8.2f kN*m/m\n"  "  Fire Mn:"     result.Mn_fire_kNm
    @printf " %-38s %8.4f  (%.1f%%)\n" "  Reduction ratio:" result.reduction_ratio (result.reduction_ratio*100)

    println("-"^72)
    restraint_str = inputs.restrained ? "Restrained" : "Unrestrained"
    println(" PRESCRIPTIVE FIRE RESISTANCE  (ACI 216.1M-14 Table 4.2 / 4.3.1.1)")
    @printf " %-38s %s\n"            "  Restraint:"           restraint_str
    @printf " %-38s %8.1f mm\n"      "  Equiv. thickness:"    result.thickness_provided_mm
    @printf " %-38s %8.1f mm  %s\n"  "  Required thickness:"  result.thickness_required_mm (result.thickness_pass ? "PASS" : "FAIL")
    @printf " %-38s %8.1f mm\n"      "  Clear cover (rebar):" result.cover_provided_mm
    @printf " %-38s %8.1f mm  %s\n"  "  Required cover:"      result.cover_required_mm (result.cover_pass ? "PASS" : "FAIL")
    max_str = isnothing(result.max_fire_rating_min) ? "None" : "$(result.max_fire_rating_min ÷ 60)-hr ($(result.max_fire_rating_min) min)"
    @printf " %-38s %s\n"            "  Max prescriptive rating:" max_str
    @printf " %-38s %s\n"            "  Overall:"             (result.prescriptive_pass ? "PASS" : "FAIL")
    println("="^72, "\n")
end
