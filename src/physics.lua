-- physics: thermal clusters and simulation
clusters = {}

function update_cluster_bbox(c)
 local reach = c.r * cfg.bbox_mult
 c.bbox = {
  x0 = flr(c.x - reach),
  y0 = flr(c.y - reach),
  x1 = ceil(c.x + reach),
  y1 = ceil(c.y + reach)
 }
end

function make_cluster(x, y, r, temp, phase)
 local c = {
  x = x,
  y = y,
  vx = 0,
  vy = 0,
  r = r or cfg.default_r,
  temp = temp != nil and temp or cfg.default_temp,
  phase = phase or 0
 }
 update_cluster_bbox(c)
 return c
end

function init_physics()
 clusters = {}
 for s in all(cfg.cluster_seeds) do
  add(clusters, make_cluster(s.x, s.y, s.r, s.temp, s.phase))
 end
end

function safe_dist(dx, dy)
 local s = cfg.dist_scale
 local sx = dx / s
 local sy = dy / s
 return sqrt(sx * sx + sy * sy) * s
end

function repel_pair(a, b)
 local dx = b.x - a.x
 local dy = b.y - a.y
 local min_dist = (a.r + b.r) * cfg.repel_margin
 local dist = safe_dist(dx, dy)
 if dist >= min_dist then return end

 local nx, ny, force
 if dist < 0.01 then
  nx, ny = 1, 0
  force = cfg.repel_strength
 else
  nx = dx / dist
  ny = dy / dist
  force = ((min_dist - dist) / min_dist) * cfg.repel_strength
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
 end
 c.temp = mid(0, c.temp, 1)
end

function update_cluster_motion(c)
 c.phase = (c.phase + cfg.wander_speed) % 1
 c.vx += cos(c.phase) * cfg.wander_force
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

function update_cluster(c)
 update_cluster_temp(c)
 update_cluster_motion(c)
 clamp_cluster_bounds(c)
 update_cluster_bbox(c)
end

function update_physics()
 apply_repulsion(clusters)
 for c in all(clusters) do
  update_cluster(c)
 end
end
