# svg.jl — Engineering cross-section SVG for composite deck fire capacity.
#
# Layout: top row = cross-section + temperature profile + strength reduction plots
#         bottom row = results summary
#
# Public API:
#   generate_svg(inputs, result) -> String   (complete SVG document)

# ─── Colour helpers ──────────────────────────────────────────────────────────

function _temp_to_hex(T_C::Float64)::String
    t = clamp(T_C / 900.0, 0.0, 1.0)
    r = round(Int, clamp(255 * min(1.0, 2*t),         0, 255))
    g = round(Int, clamp(255 * (1 - abs(2*t - 1.0)),  0, 255))
    b = round(Int, clamp(255 * max(0.0, 1 - 2*t),     0, 255))
    return @sprintf "#%02X%02X%02X" r g b
end

# ─── WH deck profile geometry ────────────────────────────────────────────────

function _wh_deck_path(left_x, slab_bot_y, rib_h_px, pitch_px, n_ribs)::String
    BF = pitch_px * 0.42
    WO = (pitch_px - BF) / 2.0
    pts = [@sprintf "%.1f,%.1f" left_x slab_bot_y]
    for i in 0:(n_ribs - 1)
        rx = left_x + i * pitch_px
        push!(pts, @sprintf "%.1f,%.1f" (rx + WO)        (slab_bot_y + rib_h_px))
        push!(pts, @sprintf "%.1f,%.1f" (rx + WO + BF)   (slab_bot_y + rib_h_px))
        push!(pts, @sprintf "%.1f,%.1f" (rx + pitch_px)  slab_bot_y)
    end
    return "M " * join(pts, " L ")
end

function _rib_polygon(i, left_x, slab_bot_y, rib_h_px, pitch_px)::String
    BF = pitch_px * 0.42
    WO = (pitch_px - BF) / 2.0
    rx = left_x + i * pitch_px
    tl, tr = rx, rx + pitch_px
    bl, br = rx + WO, rx + WO + BF
    @sprintf "%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f" tl slab_bot_y bl (slab_bot_y+rib_h_px) br (slab_bot_y+rib_h_px) tr slab_bot_y
end

# ─── Dimension annotation helpers ────────────────────────────────────────────

function _arrow_h(x1, x2, y; color="#E53935", label="")::String
    la = 7; lx = (x1 + x2) / 2
    io = IOBuffer()
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" x1 y x2 y color)
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" x1 (y-6) x1 (y+6) color)
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" x2 (y-6) x2 (y+6) color)
    print(io, @sprintf """<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s"/>""" x1 y (x1+la) (y-4) (x1+la) (y+4) color)
    print(io, @sprintf """<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s"/>""" x2 y (x2-la) (y-4) (x2-la) (y+4) color)
    if !isempty(label)
        print(io, @sprintf """<text x="%.1f" y="%.1f" text-anchor="middle" font-size="12" font-weight="bold" fill="%s">%s</text>""" lx (y-10) color label)
    end
    return String(take!(io))
end

function _arrow_v(x, y1, y2; color="#E53935", label="", right=true)::String
    la = 7
    anchor = right ? "start" : "end"
    lx = right ? x + 8 : x - 8
    ly = (y1 + y2) / 2 + 4
    io = IOBuffer()
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" x y1 x y2 color)
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" (x-5) y1 (x+5) y1 color)
    print(io, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>""" (x-5) y2 (x+5) y2 color)
    print(io, @sprintf """<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s"/>""" x y1 (x-4) (y1+la) (x+4) (y1+la) color)
    print(io, @sprintf """<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s"/>""" x y2 (x-4) (y2-la) (x+4) (y2-la) color)
    if !isempty(label)
        print(io, @sprintf """<text x="%.1f" y="%.1f" text-anchor="%s" font-size="12" font-weight="bold" fill="%s">%s</text>""" lx ly anchor color label)
    end
    return String(take!(io))
end

# ─── Results panel row helpers ───────────────────────────────────────────────

function _rrow(x, y, label, value; vcol="#1565C0")::String
    @sprintf("""<text x="%d" y="%.0f" font-size="11" fill="#212121">%s</text><text x="%d" y="%.0f" text-anchor="end" font-size="11" font-weight="bold" fill="%s">%s</text>""",
             x, y, label, x+210, y, vcol, value)
end

function _rsec(x, y, label; col="#424242")::String
    @sprintf("""<text x="%d" y="%.0f" font-size="11.5" font-weight="bold" fill="%s" letter-spacing="0.3">%s</text>""",
             x, y, col, label)
end

# ─── Plot helper: line chart with axes ───────────────────────────────────────

"""Draw a mini line chart. `data` is [(x,y),...], plotted in a box at (bx,by,bw,bh).
   x_range=(xmin,xmax), y_range=(ymin,ymax). Returns lines to push!."""
function _plot_line!(lines, data, bx, by, bw, bh, x_range, y_range; color="#2196F3", width=2.0, dash="")
    xmin, xmax = x_range
    ymin, ymax = y_range
    pts = String[]
    for (xv, yv) in data
        px = bx + (xv - xmin) / (xmax - xmin) * bw
        py = by + bh - (yv - ymin) / (ymax - ymin) * bh
        push!(pts, @sprintf "%.1f,%.1f" px py)
    end
    style = isempty(dash) ? "" : @sprintf """ stroke-dasharray="%s" """ dash
    push!(lines, @sprintf """<polyline points="%s" fill="none" stroke="%s" stroke-width="%.1f"%s stroke-linejoin="round"/>""" join(pts, " ") color width style)
end

# ─── Main SVG generator ──────────────────────────────────────────────────────

function generate_svg(inputs::FireCapacityInputs, result::FireCapacityResult)::String

    # ── Layout ───────────────────────────────────────────────────────────────
    M       = 16          # margin
    GAP     = 12          # gap between panels
    CS_W    = 520         # cross-section panel width
    PLT_W   = 280         # each plot panel width
    TOP_H   = 340         # top row height
    BOT_H   = 260         # bottom results row height
    W       = M + CS_W + GAP + PLT_W + GAP + PLT_W + M   # total width
    H       = M + TOP_H + GAP + BOT_H + M                # total height

    n_ribs   = 6
    rib_h_mm = 38.0
    pitch_mm = 152.0
    slab_w_mm = n_ribs * pitch_mm

    # Cross-section geometry
    cs_left  = M
    cs_top   = M
    draw_w   = Float64(CS_W - 120)   # leave room for dim arrows + labels
    sc       = draw_w / slab_w_mm

    slab_w_px = slab_w_mm * sc
    slab_h_px = inputs.h_mm * sc
    rib_h_px  = rib_h_mm * sc
    pitch_px  = pitch_mm * sc

    slab_top   = Float64(cs_top) + 70.0
    slab_bot   = slab_top + slab_h_px
    deck_bot   = slab_bot + rib_h_px
    slab_left  = Float64(cs_left) + 52.0
    slab_right = slab_left + slab_w_px
    # Rebar is cover_bottom_mm above the top of the ribs (= slab_bot in SVG).
    # SVG Y increases downward, so subtract cover from slab_bot.
    rebar_y    = slab_bot - inputs.cover_bottom_mm * sc

    # Plot panel positions
    plt1_left = M + CS_W + GAP
    plt2_left = plt1_left + PLT_W + GAP
    plt_top   = M

    # Results panel position
    res_top  = M + TOP_H + GAP
    res_left = M

    # Colours
    RED      = "#E53935"
    DARK_RED = "#B71C1C"
    REBAR_C  = "#1565C0"
    DECK_S   = "#37474F"
    CONC_S   = "#555555"
    FIRE_C   = "#FF3300"
    SUB_C    = "#757575"

    lines = String[]

    # ── Header ────────────────────────────────────────────────────────────────
    push!(lines, """<?xml version="1.0" encoding="UTF-8"?>""")
    push!(lines, @sprintf """<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Arial,Helvetica,sans-serif">""" W H W H)

    # ── Defs ──────────────────────────────────────────────────────────────────
    push!(lines, "<defs>")
    push!(lines, @sprintf """  <linearGradient id="fire_grad" x1="0" y1="%.1f" x2="0" y2="%.1f" gradientUnits="userSpaceOnUse">""" deck_bot slab_top)
    for (offset, T_approx, op) in [(0,830,0.20),(25,461,0.14),(50,272,0.09),(75,165,0.05),(100,118,0.02)]
        col = _temp_to_hex(Float64(T_approx))
        push!(lines, @sprintf """    <stop offset="%d%%" stop-color="%s" stop-opacity="%.2f"/>""" offset col op)
    end
    push!(lines, "  </linearGradient>")
    push!(lines, """  <pattern id="conc" x="0" y="0" width="20" height="20" patternUnits="userSpaceOnUse">""")
    push!(lines, """    <rect width="20" height="20" fill="#E8E4DC"/>""")
    push!(lines, """    <circle cx="4"  cy="5"  r="1.9" fill="#C0BDB5" opacity="0.75"/>""")
    push!(lines, """    <circle cx="13" cy="3"  r="1.4" fill="#A8A49C" opacity="0.65"/>""")
    push!(lines, """    <circle cx="9"  cy="12" r="2.1" fill="#C0BDB5" opacity="0.70"/>""")
    push!(lines, """    <circle cx="16" cy="14" r="1.6" fill="#A8A49C" opacity="0.65"/>""")
    push!(lines, """    <circle cx="2"  cy="16" r="1.2" fill="#C0BDB5" opacity="0.55"/>""")
    push!(lines, """    <circle cx="11" cy="7"  r="1.0" fill="#888480" opacity="0.50"/>""")
    push!(lines, """    <circle cx="17" cy="8"  r="1.5" fill="#C0BDB5" opacity="0.60"/>""")
    push!(lines, "  </pattern>")
    push!(lines, "</defs>")

    # ── Background ────────────────────────────────────────────────────────────
    push!(lines, @sprintf """<rect width="%d" height="%d" fill="#F0F2F5"/>""" W H)

    # Panel backgrounds
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" rx="6" fill="white" stroke="#D0D0D0" stroke-width="1"/>""" cs_left cs_top CS_W TOP_H)
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" rx="6" fill="white" stroke="#D0D0D0" stroke-width="1"/>""" plt1_left plt_top PLT_W TOP_H)
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" rx="6" fill="white" stroke="#D0D0D0" stroke-width="1"/>""" plt2_left plt_top PLT_W TOP_H)
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" rx="6" fill="white" stroke="#D0D0D0" stroke-width="1"/>""" res_left res_top (W - 2*M) BOT_H)

    # ═══════════════════════════════════════════════════════════════════════════
    # PANEL 1: Cross Section Profile
    # ═══════════════════════════════════════════════════════════════════════════
    push!(lines, @sprintf """<text x="%d" y="%d" font-size="13" font-weight="bold" fill="#212121">Cross Section Profile</text>""" (cs_left+10) (cs_top+18))
    push!(lines, @sprintf """<text x="%d" y="%d" font-size="9.5" fill="%s">WH-38-152  ·  h=%.0fmm  ·  %dmin fire  ·  ACI 216.1M-14</text>""" (cs_left+10) (cs_top+32) SUB_C inputs.h_mm inputs.duration_min)

    # Concrete fill + fire gradient
    push!(lines, @sprintf """<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="url(#conc)" stroke="none"/>""" slab_left slab_top slab_w_px slab_h_px)
    push!(lines, @sprintf """<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="url(#fire_grad)" stroke="none"/>""" slab_left slab_top slab_w_px slab_h_px)

    # Concrete outline (top + sides)
    for (x1,y1,x2,y2) in [(slab_left,slab_top,slab_right,slab_top),
                           (slab_left,slab_top,slab_left,slab_bot),
                           (slab_right,slab_top,slab_right,slab_bot)]
        push!(lines, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.8"/>""" x1 y1 x2 y2 CONC_S)
    end

    # Deck ribs with fire glow
    BF = pitch_px * 0.42
    WO = (pitch_px - BF) / 2.0

    # Semicircular heat diffusion between ribs into slab body
    for i in 0:(n_ribs - 2)
        rx = slab_left + i * pitch_px
        cx_heat = rx + pitch_px
        cy_heat = slab_bot
        n_rings = 12
        r_max = slab_h_px * 0.35
        for k in 0:(n_rings - 1)
            frac = Float64(n_rings - 1 - k) / Float64(n_rings - 1)
            r = r_max * (0.15 + 0.85 * frac)
            opacity = 0.04 + 0.22 * (1.0 - frac)
            push!(lines, @sprintf """<path d="M %.1f,%.1f A %.1f,%.1f 0 0,1 %.1f,%.1f Z" fill="#FF3300" opacity="%.2f"/>""" (cx_heat - r) cy_heat r r (cx_heat + r) cy_heat opacity)
        end
    end

    # Rib polygons with fire glow
    for i in 0:(n_ribs - 1)
        pts = _rib_polygon(i, slab_left, slab_bot, rib_h_px, pitch_px)
        push!(lines, @sprintf """<polygon points="%s" fill="url(#conc)" stroke="none"/>""" pts)
        rx = slab_left + i * pitch_px
        for (inset, opacity) in [(0.0, 0.50), (2.0, 0.38), (4.0, 0.26), (6.0, 0.16), (8.0, 0.08)]
            frac = inset / rib_h_px
            if frac >= 0.48; break; end
            itl = rx + inset * (WO / rib_h_px) * 0.8
            itr = rx + pitch_px - inset * (WO / rib_h_px) * 0.8
            ibl = rx + WO + inset
            ibr = rx + WO + BF - inset
            iy_top = slab_bot - inset * 0.5
            iy_bot = slab_bot + rib_h_px - inset
            if ibl >= ibr || iy_bot <= iy_top; break; end
            push!(lines, @sprintf """<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="#FF3300" opacity="%.2f"/>""" itl iy_top ibl iy_bot ibr iy_bot itr iy_top opacity)
        end
        push!(lines, @sprintf """<polygon points="%s" fill="none" stroke="%s" stroke-width="0.6" opacity="0.4"/>""" pts DECK_S)
    end
    push!(lines, @sprintf """<path d="%s" fill="none" stroke="%s" stroke-width="0.8" opacity="0.5"/>""" _wh_deck_path(slab_left, slab_bot, rib_h_px, pitch_px, n_ribs) DECK_S)

    # Rebar dots
    bar_spacing_px = pitch_mm * sc
    bar_r = max(3.0, inputs.bar_diam_mm * sc / 2.0)
    bx = slab_left + bar_spacing_px / 2.0
    while bx <= slab_right - bar_r
        push!(lines, @sprintf """<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#0D47A1" stroke-width="0.8"/>""" bx rebar_y bar_r REBAR_C)
        bx += bar_spacing_px
    end

    # Fire label
    cx = (slab_left + slab_right) / 2
    push!(lines, @sprintf """<text x="%.1f" y="%.1f" text-anchor="middle" font-size="11" font-weight="bold" fill="%s">▲  FIRE EXPOSURE  ▲</text>""" cx (deck_bot+18) FIRE_C)

    # Dimensions
    push!(lines, _arrow_h(slab_left, slab_right, slab_top - 18, color=RED, label=@sprintf("%.0f mm", slab_w_mm)))
    dim_x = slab_right + 28.0
    push!(lines, _arrow_v(dim_x, slab_top, slab_bot, color=RED, label=@sprintf("%.0f mm", inputs.h_mm)))
    push!(lines, _arrow_v(dim_x, slab_bot, deck_bot, color=RED, label=@sprintf("%.0f mm", rib_h_mm)))

    # Cover annotation: from rib top (slab_bot) to rebar (blue dashed, left side)
    dim_xl = slab_left - 24.0
    push!(lines, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.2" stroke-dasharray="4,3"/>""" dim_xl slab_bot dim_xl rebar_y REBAR_C)
    push!(lines, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.2"/>""" (dim_xl-3) slab_bot (dim_xl+3) slab_bot REBAR_C)
    push!(lines, @sprintf """<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.2"/>""" (dim_xl-3) rebar_y (dim_xl+3) rebar_y REBAR_C)
    push!(lines, @sprintf """<text x="%.1f" y="%.1f" text-anchor="end" font-size="8" fill="%s">c=%.0fmm</text>""" (dim_xl-5) ((slab_bot+rebar_y)/2+3) REBAR_C inputs.cover_bottom_mm)

    # Temperature labels
    ax = slab_left - 6.0
    push!(lines, @sprintf """<text x="%.1f" y="%.1f" text-anchor="end" font-size="9" fill="#555">%.0f°C</text>""" ax (slab_top+10) result.T_compression_zone_C)
    push!(lines, @sprintf """<text x="%.1f" y="%.1f" text-anchor="end" font-size="9" fill="%s">%.0f°C</text>""" ax (deck_bot+11) FIRE_C result.T_deck_C)

    # ═══════════════════════════════════════════════════════════════════════════
    # PANEL 2: Rebar Temperature — Time vs Temp at bounding depths
    # Shows the two nearest ACI 216 depth curves (60mm, 70mm) and the
    # interpolated rebar depth (68mm), with a vertical marker at the fire duration.
    # ═══════════════════════════════════════════════════════════════════════════
    p1x = plt1_left; p1y = plt_top

    # Find bounding depths from ACI 216 discrete set
    aci_depths = [5.0, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100, 125, 150, 180]
    rebar_depth = result.d_eff_mm
    d_lo_idx = findlast(d -> d <= rebar_depth, aci_depths)
    d_hi_idx = findfirst(d -> d >= rebar_depth, aci_depths)
    if d_lo_idx === nothing; d_lo_idx = 1; end
    if d_hi_idx === nothing; d_hi_idx = length(aci_depths); end
    d_lo = aci_depths[d_lo_idx]
    d_hi = aci_depths[d_hi_idx]
    if d_lo == d_hi; d_lo = aci_depths[max(1, d_lo_idx-1)]; end

    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="12" font-weight="bold" fill="#424242">Rebar Temperature</text>""" (p1x + PLT_W÷2) (p1y+18))
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="9" fill="%s">ACI 216.1M-14 — %s aggregate</text>""" (p1x + PLT_W÷2) (p1y+31) SUB_C inputs.aggregate_type)

    # Plot area: x = time (min), y = temperature (°C)
    # Zoomed: time 0–160 min, temp 0–500°C to fill the plot with the data
    pbx, pby, pbw, pbh = p1x + 44, p1y + 44, PLT_W - 56, TOP_H - 82
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" fill="white" stroke="#ccc" stroke-width="1"/>""" pbx pby pbw pbh)

    time_max = 240.0; temp_max = 500.0
    # X grid: time
    for tick in [30, 60, 90, 120, 150, 180, 240]
        tx = pbx + tick / time_max * pbw
        push!(lines, @sprintf """<line x1="%.0f" y1="%d" x2="%.0f" y2="%d" stroke="#ececec" stroke-width="1"/>""" tx pby tx (pby+pbh))
        push!(lines, @sprintf """<text x="%.0f" y="%d" text-anchor="middle" font-size="9" fill="#888">%d</text>""" tx (pby+pbh+12) tick)
    end
    # Y grid: temperature
    for tick in [0, 100, 200, 300, 400, 500]
        ty = pby + pbh - tick / temp_max * pbh
        push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%d" y2="%.0f" stroke="#ececec" stroke-width="1"/>""" pbx ty (pbx+pbw) ty)
        push!(lines, @sprintf """<text x="%d" y="%.0f" text-anchor="end" font-size="9" fill="#888">%d</text>""" (pbx-4) (ty+3) tick)
    end

    # Dense sample times for smooth curves
    times = collect(30.0:5.0:240.0)

    # Shade the band between the two bounding curves
    lo_data = Tuple{Float64,Float64}[]
    hi_data = Tuple{Float64,Float64}[]
    for t in times
        try
            T_lo_F = ACI216.temperature_within_slab(t, d_lo, inputs.aggregate_type)
            T_hi_F = ACI216.temperature_within_slab(t, d_hi, inputs.aggregate_type)
            push!(lo_data, (t, ACI216.F_to_C(T_lo_F)))
            push!(hi_data, (t, ACI216.F_to_C(T_hi_F)))
        catch
        end
    end
    # Build a filled polygon for the interpolation band
    if length(lo_data) >= 2 && length(hi_data) >= 2
        band_pts = String[]
        for (t, T) in lo_data
            px = pbx + t / time_max * pbw
            py = pby + pbh - T / temp_max * pbh
            push!(band_pts, @sprintf "%.1f,%.1f" px py)
        end
        for (t, T) in reverse(hi_data)
            px = pbx + t / time_max * pbw
            py = pby + pbh - T / temp_max * pbh
            push!(band_pts, @sprintf "%.1f,%.1f" px py)
        end
        push!(lines, @sprintf """<polygon points="%s" fill="#E53935" opacity="0.08"/>""" join(band_pts, " "))
    end

    # Plot bounding curves then interpolated rebar curve on top
    curve_specs = [
        (d_lo, "#FF9800", 1.8, "6,3"),     # shallower (hotter) — dashed
        (d_hi, "#2196F3", 1.8, "6,3"),      # deeper (cooler) — dashed
        (rebar_depth, "#E53935", 2.5, ""),   # rebar interpolated — solid bold
    ]
    for (depth, color, lw, dash) in curve_specs
        data = Tuple{Float64,Float64}[]
        for t in times
            try
                T_F = ACI216.temperature_within_slab(t, depth, inputs.aggregate_type)
                T_C = ACI216.F_to_C(T_F)
                push!(data, (t, T_C))
            catch
            end
        end
        if length(data) >= 2
            _plot_line!(lines, data, pbx, pby, pbw, pbh, (0.0, time_max), (0.0, temp_max), color=color, width=lw, dash=dash)
        end
    end

    # Vertical marker at selected fire duration
    dur_x = pbx + inputs.duration_min / time_max * pbw
    push!(lines, @sprintf """<line x1="%.0f" y1="%d" x2="%.0f" y2="%d" stroke="#555" stroke-width="1" stroke-dasharray="4,3"/>""" dur_x pby dur_x (pby+pbh))

    # Horizontal marker at rebar temperature
    T_reb_C = result.T_rebar_C
    dot_y = pby + pbh - T_reb_C / temp_max * pbh
    push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%.0f" y2="%.0f" stroke="#555" stroke-width="1" stroke-dasharray="4,3"/>""" pbx dot_y dur_x dot_y)

    # Marker dot at intersection
    push!(lines, @sprintf """<circle cx="%.0f" cy="%.0f" r="5" fill="#E53935" stroke="white" stroke-width="2"/>""" dur_x dot_y)
    # Label: value callout
    push!(lines, @sprintf """<text x="%.0f" y="%.0f" font-size="10" fill="#E53935" font-weight="bold">%.0f°C</text>""" (dur_x+8) (dot_y-6) T_reb_C)
    push!(lines, @sprintf """<text x="%.0f" y="%.0f" font-size="8" fill="#555">%dmin</text>""" (dur_x+8) (dot_y+6) inputs.duration_min)

    # Legend (bottom-right of plot area)
    lx = pbx + pbw - 100; ly = pby + pbh - 48
    push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%d" y2="%.0f" stroke="#FF9800" stroke-width="2" stroke-dasharray="6,3"/>""" lx ly (lx+16) ly)
    push!(lines, @sprintf """<text x="%d" y="%.0f" font-size="9" fill="#333">%.0fmm</text>""" (lx+20) (ly+3) d_lo)
    ly += 14
    push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%d" y2="%.0f" stroke="#2196F3" stroke-width="2" stroke-dasharray="6,3"/>""" lx ly (lx+16) ly)
    push!(lines, @sprintf """<text x="%d" y="%.0f" font-size="9" fill="#333">%.0fmm</text>""" (lx+20) (ly+3) d_hi)
    ly += 14
    push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%d" y2="%.0f" stroke="#E53935" stroke-width="2.5"/>""" lx ly (lx+16) ly)
    push!(lines, @sprintf """<text x="%d" y="%.0f" font-size="9" fill="#E53935" font-weight="bold">%.0fmm rebar</text>""" (lx+20) (ly+3) rebar_depth)

    # Axis labels
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="10" fill="#333">Time (min)</text>""" (pbx + pbw÷2) (pby+pbh+28))
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="10" fill="#333" transform="rotate(-90 %d %d)">Temperature (°C)</text>""" (pbx-32) (pby+pbh÷2) (pbx-32) (pby+pbh÷2))

    # ═══════════════════════════════════════════════════════════════════════════
    # PANEL 3: Strength Reduction Plot
    # ═══════════════════════════════════════════════════════════════════════════
    p2x = plt2_left; p2y = plt_top
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="12" font-weight="bold" fill="#424242">Strength Reduction</text>""" (p2x + PLT_W÷2) (p2y+18))
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="9" fill="%s">fy(T)/fy₀  and  fc(T)/fc₀</text>""" (p2x + PLT_W÷2) (p2y+31) SUB_C)

    sbx, sby, sbw, sbh = p2x + 48, p2y + 44, PLT_W - 64, TOP_H - 80
    push!(lines, @sprintf """<rect x="%d" y="%d" width="%d" height="%d" fill="white" stroke="#ccc" stroke-width="1"/>""" sbx sby sbw sbh)

    # x-axis range for strength plot: temperature 0-1000°C
    t_max = 1000.0

    # Grid: x = temperature (0-1000°C), y = strength fraction (0-100%)
    for tick in [200, 400, 600, 800]
        tx = sbx + tick / t_max * sbw
        push!(lines, @sprintf """<line x1="%.0f" y1="%d" x2="%.0f" y2="%d" stroke="#e8e8e8" stroke-width="1"/>""" tx sby tx (sby+sbh))
        push!(lines, @sprintf """<text x="%.0f" y="%d" text-anchor="middle" font-size="9" fill="#888">%d</text>""" tx (sby+sbh+12) tick)
    end
    for pct in [0, 20, 40, 60, 80, 100]
        sy = sby + sbh - pct / 100.0 * sbh
        push!(lines, @sprintf """<line x1="%d" y1="%.0f" x2="%d" y2="%.0f" stroke="#e8e8e8" stroke-width="1"/>""" sbx sy (sbx+sbw) sy)
        push!(lines, @sprintf """<text x="%d" y="%.0f" text-anchor="end" font-size="9" fill="#888">%d%%</text>""" (sbx-4) (sy+3) pct)
    end

    # Steel strength curve
    steel_data = Tuple{Float64,Float64}[]
    conc_data  = Tuple{Float64,Float64}[]
    for T_C in 20.0:20.0:900.0
        T_F = T_C * 9.0/5.0 + 32.0
        fs = ACI216.steel_strength_reduction(T_F) * 100.0
        fc = ACI216.concrete_strength_reduction(T_F, inputs.aggregate_type, inputs.concrete_condition) * 100.0
        push!(steel_data, (T_C, fs))
        push!(conc_data, (T_C, fc))
    end
    _plot_line!(lines, steel_data, sbx, sby, sbw, sbh, (0.0, t_max), (0.0, 100.0), color=REBAR_C, width=2.0)
    _plot_line!(lines, conc_data,  sbx, sby, sbw, sbh, (0.0, t_max), (0.0, 100.0), color="#E65100", width=2.0, dash="8,4")

    # Rebar temperature marker
    T_reb = result.T_rebar_C
    reb_sx = sbx + T_reb / t_max * sbw
    push!(lines, @sprintf """<line x1="%.0f" y1="%d" x2="%.0f" y2="%d" stroke="#888" stroke-width="1" stroke-dasharray="4,3"/>""" reb_sx sby reb_sx (sby+sbh))
    push!(lines, @sprintf """<text x="%.0f" y="%d" font-size="8" fill="#888">%.0f°C</text>""" (reb_sx+3) (sby+12) T_reb)

    # Marker dots at rebar temperature
    fy_pct = result.fraction_rebar * 100.0
    fc_pct = result.fraction_concrete * 100.0
    fy_py = sby + sbh - fy_pct / 100.0 * sbh
    fc_py = sby + sbh - fc_pct / 100.0 * sbh
    push!(lines, @sprintf """<circle cx="%.0f" cy="%.0f" r="4" fill="%s" stroke="white" stroke-width="1.5"/>""" reb_sx fy_py REBAR_C)
    push!(lines, @sprintf """<text x="%.0f" y="%.0f" font-size="8" fill="%s" font-weight="bold">%.1f%%</text>""" (reb_sx+6) (fy_py+3) REBAR_C fy_pct)
    push!(lines, @sprintf """<circle cx="%.0f" cy="%.0f" r="4" fill="#E65100" stroke="white" stroke-width="1.5"/>""" reb_sx fc_py)
    push!(lines, @sprintf """<text x="%.0f" y="%.0f" font-size="8" fill="#E65100" font-weight="bold">%.1f%%</text>""" (reb_sx+6) (fc_py+3) fc_pct)

    # Legend
    push!(lines, @sprintf """<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="%s" stroke-width="2"/>""" (sbx+4) (sby+10) (sbx+18) (sby+10) REBAR_C)
    push!(lines, @sprintf """<text x="%d" y="%d" font-size="9" fill="#333">Steel fy(T)/fy₀</text>""" (sbx+22) (sby+13))
    push!(lines, @sprintf """<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#E65100" stroke-width="2" stroke-dasharray="6,3"/>""" (sbx+4) (sby+24) (sbx+18) (sby+24))
    push!(lines, @sprintf """<text x="%d" y="%d" font-size="9" fill="#333">Concrete fc(T)/fc₀</text>""" (sbx+22) (sby+27))

    # Axis labels
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="10" fill="#333">Temperature (°C)</text>""" (sbx + sbw÷2) (sby+sbh+28))
    push!(lines, @sprintf """<text x="%d" y="%d" text-anchor="middle" font-size="10" fill="#333" transform="rotate(-90 %d %d)">Strength Retained (%%)</text>""" (sbx-34) (sby+sbh÷2) (sbx-34) (sby+sbh÷2))

    # ═══════════════════════════════════════════════════════════════════════════
    # PANEL 4: Results (bottom, full width, multi-column)
    # ═══════════════════════════════════════════════════════════════════════════
    rx0 = res_left + 14
    ry  = Float64(res_top) + 20.0

    push!(lines, @sprintf """<text x="%d" y="%.0f" font-size="13" font-weight="bold" fill="#212121">Results — %d min fire</text>""" rx0 ry inputs.duration_min)

    # Column 1: Temperatures + Strength
    c1x = rx0
    ry += 28
    push!(lines, _rsec(c1x, ry, "TEMPERATURES", col=DARK_RED))
    ry += 16
    push!(lines, _rrow(c1x, ry, @sprintf("Rebar (%.0fmm depth)", result.d_eff_mm), @sprintf("%.0f °C", result.T_rebar_C), vcol=DARK_RED))
    ry += 15
    push!(lines, _rrow(c1x, ry, "Deck surface (5mm depth)", @sprintf("%.0f °C", result.T_deck_C), vcol=DARK_RED))
    ry += 15
    push!(lines, _rrow(c1x, ry, "Compression zone (top)", @sprintf("%.0f °C", result.T_compression_zone_C), vcol=DARK_RED))
    ry += 22
    push!(lines, _rsec(c1x, ry, "STRENGTH FRACTIONS", col="#E65100"))
    ry += 16
    push!(lines, _rrow(c1x, ry, "Rebar  fy(T)/fy₀", @sprintf("%.4f", result.fraction_rebar), vcol="#E65100"))
    ry += 15
    push!(lines, _rrow(c1x, ry, "Concrete  fc(T)/fc₀", @sprintf("%.4f", result.fraction_concrete), vcol="#E65100"))
    ry += 15
    push!(lines, _rrow(c1x, ry, "Deck  fy(T)/fy₀  *excl.", @sprintf("%.4f", result.fraction_deck), vcol="#9E9E9E"))

    # Column 2: Moment Capacity + Section Analysis
    c2x = rx0 + 280
    ry2 = Float64(res_top) + 48.0
    push!(lines, _rsec(c2x, ry2, "MOMENT CAPACITY", col="#1B5E20"))
    ry2 += 16
    push!(lines, _rrow(c2x, ry2, "Mn ambient", @sprintf("%.2f kN·m/m", result.Mn_ambient_kNm), vcol="#1B5E20"))
    ry2 += 15
    push!(lines, _rrow(c2x, ry2, "Mn fire", @sprintf("%.2f kN·m/m", result.Mn_fire_kNm), vcol="#1B5E20"))
    ry2 += 15
    pct = result.reduction_ratio * 100.0
    ratio_col = pct >= 80.0 ? "#1B5E20" : pct >= 60.0 ? "#F57F17" : DARK_RED
    push!(lines, _rrow(c2x, ry2, "Reduction ratio", @sprintf("%.4f  (%.1f%%)", result.reduction_ratio, pct), vcol=ratio_col))
    ry2 += 22
    push!(lines, _rsec(c2x, ry2, "SECTION ANALYSIS", col="#4A148C"))
    ry2 += 16
    push!(lines, _rrow(c2x, ry2, "Effective depth  d", @sprintf("%.1f mm", result.d_eff_mm), vcol="#4A148C"))
    ry2 += 15
    push!(lines, _rrow(c2x, ry2, "Neutral axis c (fire)", @sprintf("%.2f mm", result.neutral_axis_depth_fire_mm), vcol="#4A148C"))
    ry2 += 15
    push!(lines, _rrow(c2x, ry2, "Stress block a (fire)", @sprintf("%.2f mm", result.stress_block_depth_fire_mm), vcol="#4A148C"))
    ry2 += 15
    push!(lines, _rrow(c2x, ry2, "Neutral axis c (amb)", @sprintf("%.2f mm", result.neutral_axis_depth_amb_mm), vcol="#4A148C"))

    # Column 3: Inputs
    c3x = rx0 + 560
    ry3 = Float64(res_top) + 48.0
    push!(lines, _rsec(c3x, ry3, "INPUTS", col="#424242"))
    ry3 += 16
    push!(lines, _rrow(c3x, ry3, "Slab depth  h", @sprintf("%.0f mm", inputs.h_mm)))
    ry3 += 15
    push!(lines, _rrow(c3x, ry3, "Rib height", @sprintf("%.0f mm", inputs.rib_height_mm)))
    ry3 += 15
    push!(lines, _rrow(c3x, ry3, "Cover (fire face)", @sprintf("%.0f mm", inputs.cover_bottom_mm)))
    ry3 += 15
    push!(lines, _rrow(c3x, ry3, "Rebar area  As", @sprintf("%.0f mm²/m", inputs.As_r_mm2)))
    ry3 += 15
    push!(lines, _rrow(c3x, ry3, "Concrete  fc", @sprintf("%.0f MPa (%s)", inputs.fc_room_MPa, inputs.aggregate_type)))
    ry3 += 15
    push!(lines, _rrow(c3x, ry3, "Fire duration", @sprintf("%d min", inputs.duration_min)))

    # Footnote
    push!(lines, @sprintf """<text x="%d" y="%d" font-size="8" fill="#AAAAAA">* Deck excluded: fy(%.0f°C)/fy₀ = %.2f  |  ACI 216.1M-14  |  Whitney stress block (ACI 318M)</text>""" (res_left+14) (res_top+BOT_H-8) result.T_deck_C result.fraction_deck)

    push!(lines, "</svg>")
    return join(lines, "\n")
end
