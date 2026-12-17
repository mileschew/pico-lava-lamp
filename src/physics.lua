-- physics: thermal clusters and simulation
clusters = {}

function make_cluster(x, y, r, temp)
 return {
  x = x,
  y = y,
  vx = 0,
  vy = 0,
  r = r or cfg.default_r,
  temp = temp != nil and temp or cfg.default_temp
 }
end

function init_physics()
 clusters = {
  make_cluster(64, 64, cfg.default_r, cfg.default_temp)
 }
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
end

function update_physics()
 for c in all(clusters) do
  update_cluster(c)
 end
end

function draw_clusters()
 for c in all(clusters) do
  circfill(c.x, c.y, c.r, cfg.wax_col)
 end
end
