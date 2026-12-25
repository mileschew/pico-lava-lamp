-- debug: overlay, logging, and playtest tuning controls
debug_enabled = true
debug_row = 1
cpu_min = nil
cpu_max = nil
cpu_sum = 0
cpu_ticks = 0

-- row: {lr, ud, lr_lbl, ud_lbl, scale, step, min, max, lr_pool, ud_pool, extra_lbl, extra_key}
debug_rows = {
 {"heat_rate", "cool_rate", "hr:", "cr:", 10000, "rate_step", "rate_min", "rate_max", false, false, "mc:", "mid_cool_rate"},
 {"t_skip", "t_skip_4", "skip:", "skip4:", 100, "thresh_step", "thresh_min", "thresh_max", true},
 {"t_rim", "t_core", "rim:", "core:", 100, "thresh_step", "thresh_min", "thresh_max", true, true},
 {"t_solid_4", "t_solid_core", "solid4:", "solid:", 100, "thresh_step", "thresh_min", "thresh_max"},
 {"bbox_mult", "cull_mult", "bbox:", "cull:", 100, "mult_step", "mult_min", "mult_max", true, true},
 {"stick_merge_in", "stick_merge_out", "sm_in:", "sm_out:", 100, "stick_merge_step", "stick_merge_min", "stick_merge_max"},
 {"stick_ramp_rate", "stick_unmerge_rate", "ramp:", "unmerge:", 100, "stick_rate_step", "stick_rate_min", "stick_rate_max"}
}

function reset_cpu_stats()
 cpu_min = nil
 cpu_max = nil
 cpu_sum = 0
 cpu_ticks = 0
end

function init_debug()
 debug_enabled = cfg.debug_default
 debug_row = 1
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

function cycle_debug_row()
 debug_row = debug_row % #debug_rows + 1
end

function adjust_heat_rate(delta)
 cfg.heat_rate = mid(cfg.rate_min, cfg.heat_rate + delta, cfg.rate_max)
end

function adjust_cool_rate(delta)
 cfg.cool_rate = mid(cfg.rate_min, cfg.cool_rate + delta, cfg.rate_max)
end

function adjust_debug_row(axis, dir)
 local r = debug_rows[debug_row]
 if not r then return end
 local is_lr = axis == "lr"
 local key = is_lr and r[1] or r[2]
 if not key then return end
 cfg[key] = mid(cfg[r[7]], cfg[key] + dir * cfg[r[6]], cfg[r[8]])
 if (is_lr and r[9] or not is_lr and r[10]) and mb_pool_baked then
  mb_pool_baked = false
  mb_row_y = 0
  mb_col_x = 0
  mb_row_groups = nil
 end
end

function format_debug_row(r)
 local sc = r[5]
 local s = r[3] .. fmt_dec(cfg[r[1]], sc) .. " " .. r[4] .. fmt_dec(cfg[r[2]], sc)
 if r[11] then
  s ..= " " .. r[11] .. fmt_dec(cfg[r[12]], sc)
 end
 return s
end

function update_debug()
 if btnp(4) then toggle_debug() end
 if not debug_enabled then return end
 if btnp(5) then cycle_debug_row() end
 if btnp(0) then adjust_debug_row("lr", -1) end
 if btnp(1) then adjust_debug_row("lr", 1) end
 if btnp(3) then adjust_debug_row("ud", -1) end
 if btnp(2) then adjust_debug_row("ud", 1) end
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
 for i = 1, #debug_rows do
  print(format_debug_row(debug_rows[i]), 2, 9 + (i - 1) * 6, i == debug_row and cfg.text_sel_col or cfg.text_col)
 end
end

function log(msg)
 printh(msg, "log.txt")
end
