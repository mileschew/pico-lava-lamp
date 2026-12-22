-- debug: overlay, logging, and playtest tuning controls
debug_enabled = true
cpu_min = nil
cpu_max = nil
cpu_sum = 0
cpu_ticks = 0

function reset_cpu_stats()
 cpu_min = nil
 cpu_max = nil
 cpu_sum = 0
 cpu_ticks = 0
end

function init_debug()
 debug_enabled = cfg.debug_default
 reset_cpu_stats()
end

function fmt_dec(n, scale)
 return flr(n * scale + 0.5) / scale
end

function toggle_debug()
 debug_enabled = not debug_enabled
 if debug_enabled then
  reset_cpu_stats()
 end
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

function record_cpu_sample(pct)
 if cpu_min == nil or cpu_ticks >= cfg.cpu_window_ticks then
  cpu_min = pct
  cpu_max = pct
  cpu_sum = pct
  cpu_ticks = 1
 else
  if pct < cpu_min then cpu_min = pct end
  if pct > cpu_max then cpu_max = pct end
  cpu_sum += pct
  cpu_ticks += 1
 end
end

function debug_cpu_hud()
 local avg = cpu_ticks > 0 and flr(cpu_sum / cpu_ticks + 0.5) or 0
 return "cpu min:" .. (cpu_min or 0) .. "% avg:" .. avg .. "% max:" .. (cpu_max or 0) .. "%"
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
    pset(s.x, s.y, (s.transfer_cd or 0) > 0 and cfg.sat_cd_debug_col or cfg.sat_debug_col)
   end
  end
  pset(c.x, c.y, cfg.bg_col)
  print(flr(c.temp * 100), c.x - 3, c.y + 2, cfg.bg_col)
 end

 record_cpu_sample(flr(stat(1) * 100 + 0.5))
 print(debug_cpu_hud(), 2, 2, cfg.text_col)
 print(
  "hr:" .. fmt_dec(cfg.heat_rate, 10000) .. " cr:" .. fmt_dec(cfg.cool_rate, 10000) .. " mc:" .. fmt_dec(cfg.mid_cool_rate, 10000),
  2, 9, cfg.text_col
 )
end

function log(msg)
 printh(msg, "log.txt")
end
