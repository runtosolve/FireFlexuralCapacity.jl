# FireFlexuralCapacity.jl

Julia package for composite deck slab flexural capacity under fire exposure.

Uses the **Whitney stress block method** (ACI 318M) with temperature-dependent material
properties from **ACI 216.1M-14**, accessed via the `ACI216.jl` package dependency.

---

## Scope

Calculates the fire-reduced moment capacity `Mn_fire` for a composite slab with:
- Top reinforcing mesh (rebar) providing the tension force
- Concrete compression zone with reduced `fc` at elevated temperature
- Steel deck **excluded** from fire capacity — at typical fire durations the deck
  reaches near-fire-surface temperature and retains < 10 % of ambient strength

Produces ambient and fire capacities, temperatures, strength fractions, and an
engineering cross-section SVG for reporting.

---

## Usage

```julia
using FireFlexuralCapacity

# Default inputs: A393 mesh, 150 mm slab, 30 mm top cover, 120 min fire
inp = FireCapacityInputs()
res = fire_moment_capacity(inp)
print_fire_capacity_summary(inp, res)

# Custom inputs
inp = FireCapacityInputs(
    h_mm           = 125.0,
    cover_top_mm   = 25.0,
    As_r_mm2       = MESH_PROPERTIES["A252"].As_mm2_per_m,
    bar_diam_mm    = MESH_PROPERTIES["A252"].bar_diam_mm,
    fy_r_room_MPa  = MESH_PROPERTIES["A252"].fy_MPa,
    fc_room_MPa    = 25.0,
    aggregate_type = "carbonate",
    duration_min   = 60,
)
res = fire_moment_capacity(inp)
svg_str = generate_svg(inp, res)
write("output.svg", svg_str)
```

### Run from the command line

```sh
cd FireFlexuralCapacity.jl
julia --project=. -e '
    using FireFlexuralCapacity
    res = fire_moment_capacity(FireCapacityInputs())
    print_fire_capacity_summary(FireCapacityInputs(), res)
'
```

### Run tests

```sh
julia --project=. test/runtests.jl
```

---

## Key types

### `FireCapacityInputs`

| Field | Default | Description |
|---|---|---|
| `b_mm` | `1000.0` | Strip width (mm) — typically 1000 for per-metre results |
| `h_mm` | `150.0` | Total slab depth (mm) |
| `fc_room_MPa` | `30.0` | Concrete compressive strength at ambient (MPa) |
| `aggregate_type` | `"carbonate"` | `"carbonate"` or `"siliceous"` (ACI 216 table selection) |
| `concrete_condition` | `"moist"` | `"moist"` or `"dry"` |
| `cover_top_mm` | `30.0` | Rebar cover measured from **top (cold) face** |
| `bar_diam_mm` | `10.0` | Rebar bar diameter (mm) |
| `As_r_mm2` | `393.0` | Rebar area per unit width (mm²/m) |
| `fy_r_room_MPa` | `500.0` | Rebar yield strength at ambient (MPa) |
| `As_p_mm2` | `0.0` | Deck steel area (mm²/m) — excluded from fire calc, kept for ambient reference |
| `fy_p_room_MPa` | `345.0` | Deck yield strength at ambient (MPa) |
| `duration_min` | `120` | Fire duration: 60, 90, 120, or 180 min |
| `beta_1` | `0.85` | Whitney stress block factor (ACI 318M) |

### `FireCapacityResult`

Key output fields: `Mn_fire_kNm`, `Mn_ambient_kNm`, `reduction_ratio`,
`T_rebar_C`, `T_deck_C`, `T_compression_zone_C`, `fraction_rebar`,
`fraction_deck`, `fraction_concrete`, `d_eff_mm`, `neutral_axis_depth_fire_mm`,
`stress_block_depth_fire_mm`.

---

## Mesh lookup table

`MESH_PROPERTIES` provides BS 4483 standard welded fabric properties:

| Mesh | Bar Ø (mm) | As (mm²/m) | fy (MPa) |
|------|-----------|------------|----------|
| A142 | 6         | 142        | 500      |
| A193 | 7         | 193        | 500      |
| A252 | 8         | 252        | 500      |
| A393 | 10        | 393        | 500      |

---

## Fire geometry convention

```
cold face (top) ─────────────────────
                 concrete fill
                 ● rebar  ← cover_top_mm from top
                 ╲___/╲___/ ← deck ribs
hot face (bot)  ▲▲ FIRE ▲▲
```

`cover_top_mm` is the cover from the **top** face.  
`rebar_dist_from_fire = h_mm - cover_top_mm` — this is what ACI 216 temperature
tables index into.

---

## Dependencies

| Package | Source |
|---|---|
| `ACI216.jl` | Local: `../SMI/ACI216.jl` |
| `Printf` | Julia stdlib |

ACI216.jl provides `temperature_within_slab()`, `steel_strength_reduction()`,
and `concrete_strength_reduction()` from digitised ACI 216.1M-14 tables.

---

## Open integration questions

See [`memory/fire_capacity_integration_questions.md`](../../../.claude/projects/C--Users-jborr-OneDrive-Desktop-My-stuff-Career-RunToSolve/memory/fire_capacity_integration_questions.md)
for decisions still needed before SMI backend/frontend integration:

1. Rebar mesh type → properties mapping (confirmed: BS 4483 standard values used)
2. Deck properties source (WH/2WH/3WH — currently **placeholder**, needs SteelDeckAPI.jl)
3. Concrete compression zone evaluation depth (currently: ambient neutral axis depth)
4. β₁ configuration — hardcode 0.85 vs ACI 318M dynamic vs user input
5. Fire duration temperature table strategy (resolved: uses ACI216.jl interpolation)
6. Deck temperature (currently: 5 mm from fire surface via ACI216.jl)
7. UI form structure for fire tab (handled by frontend team)
8. Backend integration point in `server.jl` (handled by backend team)
9. All-spans vs critical-span calculation
10. Output display cards in Results tab

---

## Limitations (v0.1.0)

- ACI216.jl depth range: 5–180 mm. Raises `ArgumentError` if rebar distance
  from fire falls outside this range.
- Deck contribution excluded from fire capacity (conservative, standard practice).
- β₁ hardcoded at 0.85 (valid for fc ≤ 28 MPa; slightly unconservative above).
- Deck properties in `DECK_PROPERTIES` are placeholders pending verification.
- One-way shear capacity under fire not implemented.
