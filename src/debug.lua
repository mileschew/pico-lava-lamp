-- debug: overlay, logging, and playtest tuning controls
debug_enabled = true

function init_debug()
 debug_enabled = cfg.debug_default
end

function fmt_dec(n, scale)
 return flr(n * scale + 0.5) / scale
end

function toggle_debug()
 debug_enabled = not debug_enabled
end

function adjust_heat_rate(delta)
 cfg.heat_rate = mid(cfg.rate_min, cfg.heat_rate + delta, cfg.rate_max)
end

function adjust_cool_rate(delta)
 cfg.cool_rate = mid(cfg.rate_min, cfg.cool_rate + delta, cfg.rate_max)
end

function update_debug()
 if btnp(4) then toggle_debug() end
 if btnp(0) then adjust_heat_rate(-cfg.rate_step) end
 if btnp(1) then adjust_heat_rate(cfg.rate_step) end
 if btnp(3) then adjust_cool_rate(-cfg.rate_step) end
 if btnp(2) then adjust_cool_rate(cfg.rate_step) end
end

function debug_cluster_hud(c)
 return "y:" .. flr(c.y + 0.5) .. " vx:" .. fmt_dec(c.vx, 100) .. " vy:" .. fmt_dec(c.vy, 100)
end

function draw_debug()
 if not debug_enabled then return end

 line(0, cfg.cool_zone_y, cfg.max_x, cfg.cool_zone_y, cfg.zone_col)
 line(0, cfg.mid_cool_zone_y, cfg.max_x, cfg.mid_cool_zone_y, cfg.zone_col)
 line(0, cfg.heat_zone_y, cfg.max_x, cfg.heat_zone_y, cfg.zone_col)

 for c in all(clusters) do
  if c.bbox != nil then
   rect(
    mid(0, c.bbox.x0, 127),
    mid(0, c.bbox.y0, 127),
    mid(0, c.bbox.x1, 127),
    mid(0, c.bbox.y1, 127),
    cfg.bbox_col
   )
  end
  if c.sats != nil then
   for s in all(c.sats) do
    pset(s.x, s.y, cfg.sat_debug_col)
   end
  end
  pset(c.x, c.y, cfg.bg_col)
  print(flr(c.temp * 100), c.x - 3, c.y + 2, cfg.bg_col)
 end

 if #clusters > 0 then
  print(debug_cluster_hud(clusters[1]), 2, 2, cfg.text_col)
 end

 print("cpu:" .. flr(stat(1) * 100 + 0.5) .. "%", 96, 2, cfg.text_col)
 print(
  "hr:" .. fmt_dec(cfg.heat_rate, 10000) .. " cr:" .. fmt_dec(cfg.cool_rate, 10000) .. " mc:" .. fmt_dec(cfg.mid_cool_rate, 10000),
  2, 9, cfg.text_col
 )
end

function log(msg)
 printh(msg, "log.txt")
end
