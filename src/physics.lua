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
 clusters = {}
end

function update_physics()
end

function draw_clusters()
 for c in all(clusters) do
  circfill(c.x, c.y, c.r, cfg.wax_col)
 end
end
