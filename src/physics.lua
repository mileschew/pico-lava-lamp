-- physics: thermal clusters and simulation
clusters = {}

function update_cluster_bbox(c)
 local m = min(cfg.cull_mult or cfg.bbox_mult, cfg.bbox_mult)
 local reach = c.r * m
 local x0 = c.x - reach
 local y0 = c.y - reach
 local x1 = c.x + reach
 local y1 = c.y + reach
 if c.sats != nil then
  for s in all(c.sats) do
   local sr = s.r * m
   if s.x - sr < x0 then x0 = s.x - sr end
   if s.y - sr < y0 then y0 = s.y - sr end
   if s.x + sr > x1 then x1 = s.x + sr end
   if s.y + sr > y1 then y1 = s.y + sr end
  end
 end
 c.bbox = {
  x0 = flr(x0),
  y0 = flr(y0),
  x1 = ceil(x1),
  y1 = ceil(y1)
 }
end

local function _pick_cycle(tbl, idx)
 return tbl[((idx - 1) % #tbl) + 1]
end

function make_satellite(c, idx, count)
 local r_scale = _pick_cycle(cfg.sat_r_scales, idx)
 local o_scale = _pick_cycle(cfg.sat_orbit_scales, idx)
 local o_speed = _pick_cycle(cfg.sat_orbit_speeds, idx)
 local k = _pick_cycle(cfg.sat_stiffness, idx)
 local sr = max(cfg.sat_r_min, c.r * r_scale)
 local orbit_r = c.r * o_scale
 local ang = (c.phase + (idx - 1) / count) % 1
 local ox = cos(ang) * orbit_r
 local oy = sin(ang) * orbit_r
 return {
  x = mid(cfg.min_x + sr, c.x + ox, cfg.max_x - sr),
  y = mid(cfg.min_y + sr, c.y + oy, cfg.max_y - sr),
  vx = 0,
  vy = 0,
  ox = ox,
  oy = oy,
  r = sr,
  k = k,
  ang = ang,
  orbit_r = orbit_r,
  o_scale = o_scale,
  target_orbit_r = orbit_r,
  transfer_cd = 0,
  orbit_speed = o_speed,
  splay_dir = (idx % 2 == 1) and 1 or -1
 }
end

function spawn_satellites(c, count)
 count = count != nil and count or cfg.sat_count
 c.sats = {}
 for i = 1, count do
  add(c.sats, make_satellite(c, i, count))
 end
end

function make_cluster(x, y, r, temp, phase, sat_count)
 local c = {
  x = x,
  y = y,
  vx = 0,
  vy = 0,
  r = r or cfg.default_r,
  temp = temp != nil and temp or cfg.default_temp,
  phase = phase or 0,
  sats = {},
  stick = {}
 }
 spawn_satellites(c, sat_count)
 update_cluster_bbox(c)
 return c
end

function init_physics()
 clusters = {}
 for s in all(cfg.cluster_seeds) do
  add(clusters, make_cluster(s.x, s.y, s.r, s.temp, s.phase, s.sat_count))
 end
 local n = #clusters
 for i = 1, n - 1 do
  for j = i + 1, n do
   local a, b = clusters[i], clusters[j]
   update_pair_stick(a, b, safe_dist(b.x - a.x, b.y - a.y), 1)
  end
 end
end

function safe_dist(dx, dy)
 local s = cfg.dist_scale
 local sx = dx / s
 local sy = dy / s
 return sqrt(sx * sx + sy * sy) * s
end

function repel_params(a, b)
 local avg_y = (a.y + b.y) * 0.5
 local t
 if cfg.repel_ramp_h <= 0 then
  t = avg_y < cfg.heat_zone_y and 1 or 0
 else
  t = mid(0, (cfg.heat_zone_y - avg_y) / cfg.repel_ramp_h, 1)
 end
 local margin = cfg.repel_margin + (cfg.repel_margin_midair - cfg.repel_margin) * t
 local strength = cfg.repel_strength + (cfg.repel_strength_midair - cfg.repel_strength) * t
 return margin, strength
end

function update_pair_stick(a, b, dist, rate, unmerge_rate)
 if a.stick == nil or b.stick == nil then return end
 rate = rate or cfg.stick_ramp_rate
 unmerge_rate = unmerge_rate or cfg.stick_unmerge_rate
 local r_sum = a.r + b.r
 local s = a.stick[b] or 0
 local avg_y = (a.y + b.y) * 0.5
 if dist < r_sum * cfg.stick_merge_in or (avg_y >= cfg.heat_zone_y and dist < r_sum * cfg.stick_merge_out) then
  s = min(1, s + rate)
 elseif s > 0 then
  if dist >= r_sum * cfg.stick_merge_out then
   s = max(0, s - unmerge_rate)
  else
   s = min(1, s + rate)
  end
 end
 local v = s > 0 and s or nil
 a.stick[b] = v
 b.stick[a] = v
end

function repel_pair(a, b)
 local dx = b.x - a.x
 local dy = b.y - a.y
 local margin, strength = repel_params(a, b)
 local min_dist = (a.r + b.r) * margin
 local dist = safe_dist(dx, dy)
 update_pair_stick(a, b, dist)
 if dist >= min_dist then return end

 local nx, ny, force
 if dist < 0.01 then
  nx, ny = 1, 0
  force = strength
 else
  nx = dx / dist
  ny = dy / dist
  force = ((min_dist - dist) / min_dist) * strength
 end

 local fx = nx * force
 local fy = ny * force
 a.vx -= fx
 a.vy -= fy
 b.vx += fx
 b.vy += fy
end

function apply_repulsion(list)
 local n = #list
 for i = 1, n - 1 do
  for j = i + 1, n do
   repel_pair(list[i], list[j])
  end
 end
end

function update_cluster_temp(c)
 if c.y > cfg.heat_zone_y then
  c.temp += cfg.heat_rate
 elseif c.y < cfg.cool_zone_y then
  c.temp -= cfg.cool_rate
 elseif c.y < cfg.mid_cool_zone_y then
  c.temp -= cfg.mid_cool_rate
 end
 c.temp = mid(0, c.temp, 1)
end

function wall_horizontal_force(c)
 local center_x = (cfg.min_x + cfg.max_x) * 0.5
 local hi_y = cfg.max_y - c.r
 local lo_y = cfg.min_y + c.r
 if c.y >= hi_y then
  local ramp = max(1, c.r)
  return mid(-1, (center_x - c.x) / ramp, 1) * cfg.bottom_center_force
 elseif c.y <= lo_y then
  local dx = c.x - center_x
  if dx > 0 then
   return cfg.top_edge_force
  elseif dx < 0 then
   return -cfg.top_edge_force
  end
 end
 return 0
end

function update_cluster_motion(c)
 c.phase = (c.phase + cfg.wander_speed) % 1
 c.vx += cos(c.phase) * cfg.wander_force + wall_horizontal_force(c)
 c.vy += cfg.gravity - c.temp * cfg.buoyancy_scale
 c.vx *= cfg.drag
 c.vy *= cfg.drag
 c.x += c.vx
 c.y += c.vy
end

function clamp_cluster_bounds(c)
 local lo_x = cfg.min_x + c.r
 local hi_x = cfg.max_x - c.r
 local lo_y = cfg.min_y + c.r
 local hi_y = cfg.max_y - c.r

 if c.x < lo_x then
  c.x = lo_x
  if c.vx < 0 then c.vx = -c.vx * cfg.wall_damping end
 elseif c.x > hi_x then
  c.x = hi_x
  if c.vx > 0 then c.vx = -c.vx * cfg.wall_damping end
 end

 if c.y < lo_y then
  c.y = lo_y
  if c.vy < 0 then c.vy = -c.vy * cfg.wall_damping end
 elseif c.y > hi_y then
  c.y = hi_y
  if c.vy > 0 then c.vy = -c.vy * cfg.wall_damping end
 end
end

function clamp_satellite_bounds(s)
 clamp_cluster_bounds(s)
end

function cluster_wall_press(c)
 local zone = cfg.sat_squish_zone
 if zone <= 0 then return 0 end
 local lo_y = cfg.min_y + c.r
 local hi_y = cfg.max_y - c.r
 local top_p = max(0, 1 - (c.y - lo_y) / zone)
 local bot_p = max(0, 1 - (hi_y - c.y) / zone)
 return mid(0, max(top_p, bot_p), 1)
end

function update_satellite(c, s, wall_press)
 if wall_press == nil then
  wall_press = cluster_wall_press(c)
 end
 if s.transfer_cd != nil and s.transfer_cd > 0 then
  s.transfer_cd -= 1
 end
 if s.target_orbit_r != nil and s.orbit_r != s.target_orbit_r then
  local diff = s.target_orbit_r - s.orbit_r
  if abs(diff) <= 0.05 then
   s.orbit_r = s.target_orbit_r
  else
   s.orbit_r += diff * cfg.sat_orbit_lerp
  end
 end
 s.ang = (s.ang + s.orbit_speed) % 1
 local ca = cos(s.ang)
 local sa = sin(s.ang)
 local ox = ca * s.orbit_r * (1 + wall_press * cfg.sat_squish_x)
 ox += s.splay_dir * s.orbit_r * cfg.sat_squish_min_x * wall_press * (1 - abs(ca))
 local oy = sa * s.orbit_r * (1 - wall_press * cfg.sat_squish_y)
 s.ox = ox
 s.oy = oy

 s.vx = (s.vx + (c.x + ox - s.x) * s.k) * cfg.sat_drag
 s.vy = (s.vy + (c.y + oy - s.y) * s.k) * cfg.sat_drag
 s.x += s.vx
 s.y += s.vy
 clamp_satellite_bounds(s)
end

function update_cluster_satellites(c)
 if c.sats == nil or #c.sats == 0 then return end
 local wp = cluster_wall_press(c)
 for s in all(c.sats) do
  update_satellite(c, s, wp)
 end
end

function transfer_satellite(src, dst, sat)
 if src == nil or dst == nil or sat == nil or src == dst then return false end
 if src.sats == nil or dst.sats == nil then return false end
 if not del(src.sats, sat) then return false end
 add(dst.sats, sat)
 local dx = sat.x - dst.x
 local dy = sat.y - dst.y
 if abs(dx) >= 0.01 or abs(dy) >= 0.01 then
  sat.ang = atan2(dx, dy)
 end
 if abs(dx) >= 0.01 then
  sat.splay_dir = dx >= 0 and 1 or -1
 end
 local o_scale = sat.o_scale or cfg.sat_orbit_scales[1]
 sat.target_orbit_r = dst.r * o_scale
 sat.transfer_cd = cfg.sat_transfer_cd
 update_cluster_bbox(src)
 update_cluster_bbox(dst)
 return true
end

local function _scan_sat_transfer(src, dst, best_ratio, best_src, best_dst, best_sat)
 if #src.sats <= cfg.sat_min_count or #dst.sats >= cfg.sat_max_count then
  return best_ratio, best_src, best_dst, best_sat
 end
 for s in all(src.sats) do
  if (s.transfer_cd or 0) <= 0 then
   local ds = safe_dist(s.x - src.x, s.y - src.y)
   local dd = safe_dist(s.x - dst.x, s.y - dst.y)
   if ds > 0.01 and dd < ds * best_ratio then
    best_ratio = dd / ds
    best_src, best_dst, best_sat = src, dst, s
   end
  end
 end
 return best_ratio, best_src, best_dst, best_sat
end

function transfer_satellites(list)
 local n = #list
 local margin = cfg.sat_transfer_margin
 for i = 1, n - 1 do
  local a = list[i]
  if a.stick != nil and a.sats != nil then
   for j = i + 1, n do
    local b = list[j]
    if b.sats != nil and a.stick[b] == 1 then
     local br, bs, bd, bsat = _scan_sat_transfer(a, b, margin, nil, nil, nil)
     br, bs, bd, bsat = _scan_sat_transfer(b, a, br, bs, bd, bsat)
     if bsat != nil then
      transfer_satellite(bs, bd, bsat)
     end
    end
   end
  end
 end
end

function update_cluster(c)
 update_cluster_temp(c)
 update_cluster_motion(c)
 clamp_cluster_bounds(c)
 update_cluster_satellites(c)
 update_cluster_bbox(c)
end

function update_physics()
 apply_repulsion(clusters)
 for c in all(clusters) do
  update_cluster(c)
 end
 transfer_satellites(clusters)
end
