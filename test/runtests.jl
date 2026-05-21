# runtests.jl - FireFlexuralCapacity.jl test suite

using Test

# Activate package environment so ACI216 path resolves
import Pkg
Pkg.activate(joinpath(@__DIR__, ".."))
Pkg.instantiate()

include(joinpath(@__DIR__, "..", "src", "FireFlexuralCapacity.jl"))
using .FireFlexuralCapacity

@testset "FireFlexuralCapacity Tests" begin

    # Default inputs: 8mm bar @ 152mm pitch, 150mm slab, 30mm cover from rib, 120min, carbonate
    inp = FireCapacityInputs()
    res = fire_moment_capacity(inp)

    @testset "Temperatures are physically reasonable" begin
        @test 20.0 < res.T_rebar_C < 600.0          # rebar is cool (deep in slab)
        @test res.T_deck_C > 500.0                   # deck is very hot (near fire)
        @test res.T_rebar_C < res.T_deck_C           # rebar cooler than deck
        @test res.T_compression_zone_C < res.T_rebar_C  # top is cooler than rebar
    end

    @testset "Strength fractions are in [0,1]" begin
        @test 0.0 <= res.fraction_rebar    <= 1.0
        @test 0.0 <= res.fraction_deck     <= 1.0
        @test 0.0 <= res.fraction_concrete <= 1.0
        @test res.fraction_rebar > res.fraction_deck  # rebar cooler than deck
    end

    @testset "Moment capacity is reduced but positive" begin
        @test res.Mn_fire_kNm > 0.0
        @test res.Mn_ambient_kNm > 0.0
        @test res.Mn_fire_kNm <= res.Mn_ambient_kNm   # fire always reduces capacity
        @test 0.0 < res.reduction_ratio <= 1.0
    end

    @testset "Section analysis is consistent" begin
        @test res.stress_block_depth_fire_mm ≈ inp.beta_1 * res.neutral_axis_depth_fire_mm
        @test res.d_eff_mm ≈ inp.rib_height_mm + inp.cover_bottom_mm
        @test res.rebar_dist_from_fire_mm ≈ inp.rib_height_mm + inp.cover_bottom_mm
    end

    @testset "Longer fire = lower capacity" begin
        res60  = fire_moment_capacity(FireCapacityInputs(duration_min=60))
        res120 = fire_moment_capacity(FireCapacityInputs(duration_min=120))
        res180 = fire_moment_capacity(FireCapacityInputs(duration_min=180))
        # Longer fire -> hotter rebar -> less capacity
        @test res60.T_rebar_C  < res120.T_rebar_C  < res180.T_rebar_C
        @test res60.Mn_fire_kNm > res120.Mn_fire_kNm > res180.Mn_fire_kNm
    end

    @testset "Deeper cover = cooler rebar = more capacity" begin
        res30 = fire_moment_capacity(FireCapacityInputs(cover_bottom_mm=30.0))
        res50 = fire_moment_capacity(FireCapacityInputs(cover_bottom_mm=50.0))
        @test res50.T_rebar_C < res30.T_rebar_C     # deeper = farther from fire = cooler
        @test res50.Mn_fire_kNm > res30.Mn_fire_kNm # cooler = stronger
    end

    @testset "Excessive cover throws ArgumentError" begin
        # rib_height(38) + cover(160) = 198mm > ACI216 max 180mm
        @test_throws ArgumentError fire_moment_capacity(
            FireCapacityInputs(cover_bottom_mm=160.0)
        )
    end

    @testset "All mesh types run without error" begin
        for (mesh, props) in MESH_PROPERTIES
            inp_m = FireCapacityInputs(As_r_mm2=props.area_mm2_per_m, bar_diam_mm=props.diam_mm, fy_r_room_MPa=props.fy_MPa)
            res_m = fire_moment_capacity(inp_m)
            @test res_m.Mn_fire_kNm > 0.0
        end
    end

    @testset "SVG generation returns non-empty string" begin
        svg_str = generate_svg(inp, res)
        @test length(svg_str) > 100
        @test occursin("<svg", svg_str)
        @test occursin("</svg>", svg_str)
    end

    println("\nAll tests passed.")
    println("\nSample result: 8mm bar @ 152mm / 150mm slab / 30mm cover from rib / 120min / carbonate:")
    print_fire_capacity_summary(inp, res)
end
