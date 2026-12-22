-- metaball: 16.16-safe field evaluation and coarse-to-fine budgeted renderer
mb_row_y = 0
mb_balls = nil
mb_groups = nil
mb_pool_cache = nil
mb_pool_y0 = 128
mb_pool_baked = false

local _bx, _by, _kx, _ky, _sy2, _gs, _ge = {}, {}, {}, {}, {}, {}, {}
local _grp, _gsum = {}, {}
local _pa, _pb, _ps, _ge2 = {}, {}, {}, {}
local _pm = 0
local _n, _ng, _use_grp, _blk_mode, _blk_s, _fw, _pc
local _tskip, _tskip4, _trim, _tcore, _tsol4, _tsol, _rimc, _corec

-- Returns normalization weight so f(q) = w * (1 - q)^3 equals 1.0 at radius r.
function field_weight()
 local m = cfg.bbox_mult
 local t = 1 - 1 / (m * m)
 return 1 / (t * t * t)
end

-- Precomputes compact-support inverse-extent factors and influence bbox.
function make_field_ball(x, y, rx, ry)
 ry = ry or rx
 if not rx or rx <= 0 or ry <= 0 then
  return {
   x = x, y = y, rx = 0, ry = 0,
   kx = 0, ky = 0, w = 0,
   x0 = 1, y0 = 1, x1 = 0, y1 = 0
  }
 end
 local m = cfg.bbox_mult
 local cm = min(cfg.cull_mult or m, m)
 local half_x = rx * m
 local half_y = ry * m
 local cull_x = rx * cm
 local cull_y = ry * cm
 return {
  x = x,
  y = y,
  rx = rx,
  ry = ry,
  kx = 1 / half_x,
  ky = 1 / half_y,
  w = field_weight(),
  x0 = flr(x - cull_x),
  y0 = flr(y - cull_y),
  x1 = ceil(x + cull_x),
  y1 = ceil(y + cull_y)
 }
end

local function _ball_raw(px, py, b)
 if b.w <= 0 or px < b.x0 or px > b.x1 or py < b.y0 or py > b.y1 then
  return 0
 end
 local sx = (px - b.x) * b.kx
 local sy = (py - b.y) * b.ky
 local q = sx * sx + sy * sy
 if q >= 1 then return 0 end
 local t = 1 - q
 return t * t * t
end

-- Evaluates a single ball's compact-support field contribution at (px, py).
function ball_field(px, py, b)
 if b.w == nil then
  b = make_field_ball(b.x, b.y, b.rx or b.r, b.ry or b.r)
 end
 return _ball_raw(px, py, b) * b.w
end

-- Sums field contributions from all precomputed balls at (px, py).
function eval_field(px, py, balls)
 local sum = 0
 for i = 1, #balls do
  sum += ball_field(px, py, balls[i])
 end
 return sum
end

local function _mix_groups(grp, gv, k)
 local best = 0
 for i = 1, k do
  local e = gv[i]
  local st = grp[i].stick
  if st != nil then
   for j = 1, k do
    if j != i then
     local s = st[grp[j].cluster]
     if s != nil then e += s * gv[j] end
    end
   end
  end
  if e > best then best = e end
 end
 return best
end

-- Flat precomputed-pair mixer for rare 3+ cluster mixed-stick blocks.
local function _mix_blk(gv, ng)
 local ge2, pa, pb, ps = _ge2, _pa, _pb, _ps
 for i = 1, ng do ge2[i] = gv[i] end
 for p = 1, _pm do
  local a, b, s = pa[p], pb[p], ps[p]
  ge2[a] += s * gv[b]
  ge2[b] += s * gv[a]
 end
 local best = 0
 for i = 1, ng do
  if ge2[i] > best then best = ge2[i] end
 end
 return best
end

-- Evaluates cluster groups with intra-cluster sum and pairwise contact-hysteresis blending.
function eval_groups_field(px, py, groups, pool_cache)
 local pval = (pool_cache != nil and pool_cache[py] != nil) and pool_cache[py][px] or 0
 local ag, av, k = {}, {}, 0
 for g = 1, #groups do
  local grp = groups[g]
  if grp.x0 <= grp.x1 and px >= grp.x0 and px <= grp.x1 and py >= grp.y0 and py <= grp.y1 then
   local gsum = 0
   local gballs = grp.balls
   for i = 1, #gballs do
    gsum += _ball_raw(px, py, gballs[i])
   end
   if gsum > 0 then
    k += 1
    ag[k] = grp
    av[k] = gsum
   end
  end
 end
 return pval + _mix_groups(ag, av, k) * field_weight()
end

-- Maps a scalar field value to background, outer rim, or inner core color.
function field_color(val)
 if val >= cfg.t_core then
  return cfg.wax_core_col
 elseif val >= cfg.t_rim then
  return cfg.wax_rim_col
 else
  return cfg.bg_col
 end
end

-- Builds a flat list of precomputed field balls from clusters (with satellites) and base pool.
function build_metaballs(cluster_list, pool_list)
 cluster_list = cluster_list or clusters
 pool_list = pool_list or cfg.base_pool
 local balls = {}
 for c in all(cluster_list) do
  add(balls, make_field_ball(c.x, c.y, c.r, c.r))
  if c.sats != nil then
   for s in all(c.sats) do
    add(balls, make_field_ball(s.x, s.y, s.r, s.r))
   end
  end
 end
 for p in all(pool_list) do
  add(balls, make_field_ball(p.x, p.y, p.rx, p.ry))
 end
 return balls
end

-- Builds cluster groups pairing one combined influence bbox with parent + satellite balls.
function build_cluster_groups(cluster_list)
 cluster_list = cluster_list or clusters
 local groups = {}
 for c in all(cluster_list) do
  local pb = make_field_ball(c.x, c.y, c.r, c.r)
  local gballs = {pb}
  local x0, y0, x1, y1 = pb.x0, pb.y0, pb.x1, pb.y1
  if c.sats != nil then
   for s in all(c.sats) do
    local sb = make_field_ball(s.x, s.y, s.r, s.r)
    add(gballs, sb)
    if sb.w > 0 then
     if x0 > x1 then
      x0, y0, x1, y1 = sb.x0, sb.y0, sb.x1, sb.y1
     else
      x0, y0 = min(x0, sb.x0), min(y0, sb.y0)
      x1, y1 = max(x1, sb.x1), max(y1, sb.y1)
     end
    end
   end
  end
  local snap = nil
  if c.stick != nil then
   for k, v in pairs(c.stick) do
    snap = snap or {}
    snap[k] = v
   end
  end
  add(groups, {x0 = x0, y0 = y0, x1 = x1, y1 = y1, balls = gballs, cluster = c, stick = snap})
 end
 -- Merge fused (stick == 1) clusters that share identical stick weights to all other groups.
 local i = 1
 while i < #groups do
  local a = groups[i]
  local ast = a.stick
  local j = i + 1
  while j <= #groups do
   local b = groups[j]
   if ast != nil and ast[b.cluster] == 1 then
    local bst = b.stick
    local same = true
    for k = 1, #groups do
     if k != i and k != j then
      local ck = groups[k].cluster
      if (ast[ck] or 0) != ((bst and bst[ck]) or 0) then
       same = false
       break
      end
     end
    end
    if same then
     for ball in all(b.balls) do add(a.balls, ball) end
     if b.x0 <= b.x1 then
      if a.x0 > a.x1 then
       a.x0, a.y0, a.x1, a.y1 = b.x0, b.y0, b.x1, b.y1
      else
       a.x0, a.y0 = min(a.x0, b.x0), min(a.y0, b.y0)
       a.x1, a.y1 = max(a.x1, b.x1), max(a.y1, b.y1)
      end
     end
     deli(groups, j)
    else
     j += 1
    end
   else
    j += 1
   end
  end
  i += 1
 end
 return groups
end

-- Collects cluster groups whose combined influence bbox overlaps [x0, y0, x1, y1].
function collect_groups_in_rect(groups, x0, y0, x1, y1)
 local out = {}
 for i = 1, #groups do
  local g = groups[i]
  if bbox_overlaps(g, x0, y0, x1, y1) then
   add(out, g)
  end
 end
 return out
end

-- Returns true when a ball's influence bbox is non-empty and overlaps [x0, y0, x1, y1].
function bbox_overlaps(b, x0, y0, x1, y1)
 return b.x0 <= b.x1 and b.y0 <= b.y1 and
  b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0
end

-- Collects active balls whose influence bbox overlaps [x0, y0, x1, y1].
function collect_balls_in_rect(balls, x0, y0, x1, y1)
 local out = {}
 for i = 1, #balls do
  local b = balls[i]
  if b.w > 0 and b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0 then
   add(out, b)
  end
 end
 return out
end

-- Guards solid-core fast-fills so rectfill never bridges a max() crease between different clusters.
local function _is_same_solid(w00, w10, w01, w11, m00, m10, m01, m11, thresh)
 return w00 == w10 and w00 == w01 and w00 == w11 and
  m00 >= thresh and m10 >= thresh and m01 >= thresh and m11 >= thresh
end

-- Evaluates the field (flat sum or contact-hysteresis inter-cluster max/sum) at a single corner.
local function _eval_corner(px, py)
 local pval = (_pc != nil and _pc[py] != nil) and _pc[py][px] or 0
 local bx, by, kx, ky = _bx, _by, _kx, _ky
 if not _use_grp then
  local csum = 0
  for i = 1, _n do
   local sx = (px - bx[i]) * kx[i]
   local sy = (py - by[i]) * ky[i]
   local q = sx * sx + sy * sy
   if q < 1 then
    local t = 1 - q
    csum += t * t * t
   end
  end
  local v = pval + csum * _fw
  return v, 1, v
 end

 local gs, ge, ng, gv = _gs, _ge, _ng, _gsum
 local best, total, win_g = 0, 0, 0
 for g = 1, ng do
  local gsum = 0
  for i = gs[g], ge[g] do
   local sx = (px - bx[i]) * kx[i]
   local sy = (py - by[i]) * ky[i]
   local q = sx * sx + sy * sy
   if q < 1 then
    local t = 1 - q
    gsum += t * t * t
   end
  end
  gv[g] = gsum
  total += gsum
  if gsum > best then
   best = gsum
   win_g = g
  end
 end
 local comb = _blk_mode == 0 and best or (_blk_mode == 1 and (best + (total - best) * _blk_s) or _mix_blk(gv, ng))
 return pval + comb * _fw, win_g, pval + best * _fw
end

-- Renders a 4x4 (or clipped) multi-cluster crease sub-block at 1x1 pixel precision.
local function _render_subblock_1x1(qx0, qy0, qx1, qy1)
 local bx, by, kx, ky, sy2 = _bx, _by, _kx, _ky, _sy2
 local n, fw, pc = _n, _fw, _pc
 local t_rim, t_core, rim_col, core_col = _trim, _tcore, _rimc, _corec
 local gs, ge, ng = _gs, _ge, _ng
 local mode, bs, gv = _blk_mode, _blk_s, _gsum

 for py = qy0, qy1 do
  for i = 1, n do
   local sy = (py - by[i]) * ky[i]
   sy2[i] = sy * sy
  end
  local prow = pc != nil and pc[py] or nil
  if mode == 0 then
   for px = qx0, qx1 do
    local pval = prow != nil and prow[px] or 0
    local best = 0
    for g = 1, ng do
     local gsum = 0
     for i = gs[g], ge[g] do
      local sx = (px - bx[i]) * kx[i]
      local q = sx * sx + sy2[i]
      if q < 1 then
       local t = 1 - q
       gsum += t * t * t
      end
     end
     if gsum > best then best = gsum end
    end
    local sum = pval + best * fw
    if sum >= t_rim then
     pset(px, py, sum >= t_core and core_col or rim_col)
    end
   end
  else
   for px = qx0, qx1 do
    local pval = prow != nil and prow[px] or 0
    local best, total = 0, 0
    for g = 1, ng do
     local gsum = 0
     for i = gs[g], ge[g] do
      local sx = (px - bx[i]) * kx[i]
      local q = sx * sx + sy2[i]
      if q < 1 then
       local t = 1 - q
       gsum += t * t * t
      end
     end
     gv[g] = gsum
     total += gsum
     if gsum > best then best = gsum end
    end
    local comb = mode == 1 and (best + (total - best) * bs) or _mix_blk(gv, ng)
    local sum = pval + comb * fw
    if sum >= t_rim then
     pset(px, py, sum >= t_core and core_col or rim_col)
    end
   end
  end
 end
end

-- Bilinearly interpolates non-creased quadrants; preserves exact 1x1 on multi-cluster creases.
local function _render_quadrant(qx0, qy0, qx1, qy1, q00, q10, q01, q11, solid, inv_dx, inv_dy)
 if not _use_grp then
  local t_rim, t_core, rim_col, core_col = _trim, _tcore, _rimc, _corec
  if q00 < t_rim and q10 < t_rim and q01 < t_rim and q11 < t_rim then
   return
  end
  if q00 >= t_core and q10 >= t_core and q01 >= t_core and q11 >= t_core then
   rectfill(qx0, qy0, qx1, qy1, core_col)
   return
  end
  if q00 >= t_rim and q10 >= t_rim and q01 >= t_rim and q11 >= t_rim and
     q00 < t_core and q10 < t_core and q01 < t_core and q11 < t_core then
   rectfill(qx0, qy0, qx1, qy1, rim_col)
   return
  end
  local dl = (q01 - q00) * inv_dy
  local dr = (q11 - q10) * inv_dy
  local vl, vr = q00, q10
  for py = qy0, qy1 do
   local dv = (vr - vl) * inv_dx
   local v = vl
   for px = qx0, qx1 do
    if v >= t_rim then
     pset(px, py, v >= t_core and core_col or rim_col)
    end
    v += dv
   end
   vl += dl
   vr += dr
  end
  return
 end

 if q00 < _tskip4 and q10 < _tskip4 and q01 < _tskip4 and q11 < _tskip4 then
  return
 end
 if solid then
  rectfill(qx0, qy0, qx1, qy1, _corec)
  return
 end
 _render_subblock_1x1(qx0, qy0, qx1, qy1)
end

-- Precomputes static compact-support base-pool field values from pool_y0 to bottom.
function build_pool_cache(pool_list)
 pool_list = pool_list or cfg.base_pool
 local pool_balls = build_metaballs({}, pool_list)
 local bx, by, kx, ky, sy2 = {}, {}, {}, {}, {}
 local n = 0
 local min_y0 = cfg.screen_h
 for b in all(pool_balls) do
  if b.w > 0 then
   n += 1
   bx[n] = b.x
   by[n] = b.y
   kx[n] = b.kx
   ky[n] = b.ky
   if b.y0 < min_y0 then min_y0 = b.y0 end
  end
 end
 if n == 0 then
  return {vis_y0 = cfg.screen_h}, cfg.screen_h
 end

 local bs = cfg.block_size
 local pool_y0 = max(0, flr(min_y0 / bs) * bs)
 local cache = {}
 local w = cfg.screen_w - 1
 local h = cfg.screen_h - 1
 local fw = field_weight()
 local t_skip = cfg.t_skip
 local min_vis_y = cfg.screen_h

 for py = pool_y0, h do
  for i = 1, n do
   local sy = (py - by[i]) * ky[i]
   sy2[i] = sy * sy
  end
  local row = {}
  for px = 0, w do
   local csum = 0
   for i = 1, n do
    local sx = (px - bx[i]) * kx[i]
    local q = sx * sx + sy2[i]
    if q < 1 then
     local t = 1 - q
     csum += t * t * t
    end
   end
   local sum = csum * fw
   row[px] = sum
   if py < min_vis_y and sum >= t_skip then
    min_vis_y = py
   end
  end
  cache[py] = row
 end

 local vis_y0 = min_vis_y < cfg.screen_h and max(0, flr(min_vis_y / bs) * bs) or cfg.screen_h
 cache.vis_y0 = vis_y0
 return cache, vis_y0
end

-- Evaluates and renders a single 8x8 block using coarse-to-fine 8x8 -> 4x4 -> 1x1 subdivision.
local function _render_block_8x8(x0, y0, x1, y1)
 local c00, w00, m00 = _eval_corner(x0, y0)
 local c10, w10, m10 = _eval_corner(x1, y0)
 local c01, w01, m01 = _eval_corner(x0, y1)
 local c11, w11, m11 = _eval_corner(x1, y1)

 if c00 < _tskip and c10 < _tskip and c01 < _tskip and c11 < _tskip then
  return
 elseif _is_same_solid(w00, w10, w01, w11, m00, m10, m01, m11, _tsol) then
  rectfill(x0, y0, x1, y1, _corec)
  return
 end

 local xm = min(x0 + 4, x1)
 local ym = min(y0 + 4, y1)
 local x_mid = min(x0 + 3, x1)
 local y_mid = min(y0 + 3, y1)
 local inv_lx = xm > x0 and 1 / (xm - x0) or 0
 local inv_rx = x1 > xm and 1 / (x1 - xm) or 0
 local inv_ty = ym > y0 and 1 / (ym - y0) or 0
 local inv_by = y1 > ym and 1 / (y1 - ym) or 0
 local cm0, wm0, mm0 = _eval_corner(xm, y0)
 local c0m, w0m, m0m = _eval_corner(x0, ym)
 local cmm, wmm, mmm = _eval_corner(xm, ym)
 local c1m, w1m, m1m = _eval_corner(x1, ym)
 local cm1, wm1, mm1 = _eval_corner(xm, y1)

 _render_quadrant(
  x0, y0, x_mid, y_mid, c00, cm0, c0m, cmm,
  _is_same_solid(w00, wm0, w0m, wmm, m00, mm0, m0m, mmm, _tsol4),
  inv_lx, inv_ty
 )
 if xm <= x1 and x_mid < x1 then
  _render_quadrant(
   xm, y0, x1, y_mid, cm0, c10, cmm, c1m,
   _is_same_solid(wm0, w10, wmm, w1m, mm0, m10, mmm, m1m, _tsol4),
   inv_rx, inv_ty
  )
 end
 if ym <= y1 and y_mid < y1 then
  _render_quadrant(
   x0, ym, x_mid, y1, c0m, cmm, c01, cm1,
   _is_same_solid(w0m, wmm, w01, wm1, m0m, mmm, m01, mm1, _tsol4),
   inv_lx, inv_by
  )
 end
 if xm <= x1 and ym <= y1 and x_mid < x1 and y_mid < y1 then
  _render_quadrant(
   xm, ym, x1, y1, cmm, c1m, cm1, c11,
   _is_same_solid(wmm, w1m, wm1, w11, mmm, m1m, mm1, m11, _tsol4),
   inv_rx, inv_by
  )
 end
end

-- Pre-renders the static base-pool strip once into user RAM for fast memcpy restore.
function bake_pool_buffer(pool_cache, vis_y0)
 if pool_cache == nil or vis_y0 == nil or vis_y0 >= cfg.screen_h then
  mb_pool_baked = true
  return
 end
 local prev_page = peek(0x5f55)
 local w = cfg.screen_w - 1
 local h = cfg.screen_h - 1
 local t_rim = cfg.t_rim
 local t_core = cfg.t_core
 local rim_col = cfg.wax_rim_col
 local core_col = cfg.wax_core_col
 poke(0x5f55, 0x00)
 rectfill(0, vis_y0, w, h, cfg.bg_col)
 for py = vis_y0, h do
  local row = pool_cache[py]
  if row != nil then
   for px = 0, w do
    local v = row[px]
    if v >= t_rim then
     pset(px, py, v >= t_core and core_col or rim_col)
    end
   end
  end
 end
 poke(0x5f55, prev_page)
 memcpy(cfg.pool_buf_addr, cfg.backbuffer_addr + vis_y0 * 64, (cfg.screen_h - vis_y0) * 64)
 mb_pool_baked = true
end

-- Renders one horizontal strip [y0, y1] of 8x8 -> 4x4 -> 1x1 blocks for cluster groups or flat balls.
function render_metaball_row(y0, y1, items, pool_cache, pool_baked)
 local need_pool = not pool_baked and pool_cache != nil and pool_cache.vis_y0 != nil and y1 >= pool_cache.vis_y0
 local is_groups = #items > 0 and items[1].balls != nil
 local row_items = {}

 if is_groups then
  for i = 1, #items do
   local g = items[i]
   if g.x0 <= g.x1 and g.y0 <= y1 and g.y1 >= y0 then
    add(row_items, g)
   end
  end
 else
  for i = 1, #items do
   local b = items[i]
   if b.w > 0 and b.y0 <= y1 and b.y1 >= y0 then
    add(row_items, b)
   end
  end
 end

 if #row_items == 0 and not need_pool then return end

 local bs = cfg.block_size
 local w = cfg.screen_w - 1
 local rn = #row_items
 local bx, by, kx, ky, gs, ge = _bx, _by, _kx, _ky, _gs, _ge
 _tskip = cfg.t_skip
 _tskip4 = cfg.t_skip_4
 _trim = cfg.t_rim
 _tcore = cfg.t_core
 _tsol4 = cfg.t_solid_4
 _tsol = cfg.t_solid_core
 _rimc = cfg.wax_rim_col
 _corec = cfg.wax_core_col
 _fw = field_weight()
 _pc = pool_cache

 for x0 = 0, w, bs do
  local x1 = min(x0 + bs - 1, w)
  local n = 0
  local ng = 0

  if is_groups then
   for i = 1, rn do
    local g = row_items[i]
    if g.x0 <= x1 and g.x1 >= x0 then
     local gballs = g.balls
     local s_idx = n + 1
     for j = 1, #gballs do
      local b = gballs[j]
      if b.w > 0 and b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0 then
       n += 1
       bx[n] = b.x
       by[n] = b.y
       kx[n] = b.kx
       ky[n] = b.ky
      end
     end
     if n >= s_idx then
      ng += 1
      gs[ng] = s_idx
      ge[ng] = n
      _grp[ng] = g
     end
    end
   end
  else
   for i = 1, rn do
    local b = row_items[i]
    if b.x0 <= x1 and b.x1 >= x0 then
     n += 1
     bx[n] = b.x
     by[n] = b.y
     kx[n] = b.kx
     ky[n] = b.ky
    end
   end
  end

  if n > 0 or need_pool then
   _n = n
   _ng = ng
   if not is_groups or ng <= 1 then
    _use_grp = false
   else
    local all_one, all_zero, last_s, pm = true, true, 0, 0
    for a = 1, ng - 1 do
     local st = _grp[a].stick
     for b = a + 1, ng do
      local s = (st and st[_grp[b].cluster]) or 0
      last_s = s
      if s < 1 then all_one = false end
      if s > 0 then
       all_zero = false
       pm += 1
       _pa[pm] = a
       _pb[pm] = b
       _ps[pm] = s
      end
     end
    end
    _pm = pm
    _use_grp = not all_one
    _blk_mode = all_zero and 0 or (ng == 2 and 1 or 2)
    _blk_s = last_s
   end
   _render_block_8x8(x0, y0, x1, y1)
  end
 end
end

-- Renders the full 128x128 metaball field using 8x8 -> 1x1 coarse-to-fine blocks.
function draw_metaballs(balls)
 balls = balls or build_metaballs(clusters, cfg.base_pool)
 local bs = cfg.block_size
 local h = cfg.screen_h - 1
 for y0 = 0, h, bs do
  render_metaball_row(y0, min(y0 + bs - 1, h), balls, nil)
 end
end

-- Renders one 8x8 block row into the spritesheet backbuffer, restoring baked pool rows.
local function _render_backbuffer_row(y0, items, pool_cache, use_baked)
 local y1 = min(y0 + cfg.block_size - 1, cfg.screen_h - 1)
 local row_baked = use_baked and y0 >= mb_pool_y0
 if row_baked then
  memcpy(cfg.backbuffer_addr + y0 * 64, cfg.pool_buf_addr + (y0 - mb_pool_y0) * 64, (y1 - y0 + 1) * 64)
 else
  rectfill(0, y0, cfg.screen_w - 1, y1, cfg.bg_col)
 end
 render_metaball_row(y0, y1, items, pool_cache, row_baked)
end

-- Advances the metaball pass row cursor until CPU budget or max_rows is reached; publishes on wrap.
function step_metaball_pass(max_rows, budget_fn)
 if mb_pool_cache == nil or not mb_pool_baked then
  mb_pool_cache, mb_pool_y0 = build_pool_cache(cfg.base_pool)
  bake_pool_buffer(mb_pool_cache, mb_pool_y0)
 end
 if mb_row_y == 0 or mb_groups == nil then
  mb_groups = build_cluster_groups(clusters)
 end
 local bs = cfg.block_size
 local h = cfg.screen_h
 local limit = max_rows or ceil(h / bs)
 local budget = cfg.cpu_budget
 local use_baked = mb_pool_baked and mb_pool_y0 < h
 local rows_done, published = 0, false
 poke(0x5f55, 0x00)
 while rows_done < limit and mb_row_y < h do
  if rows_done > 0 and (budget_fn and budget_fn() or stat(1)) >= budget then
   break
  end
  _render_backbuffer_row(mb_row_y, mb_groups, mb_pool_cache, use_baked)
  mb_row_y += bs
  rows_done += 1
 end
 poke(0x5f55, 0x60)
 if mb_row_y >= h then
  memcpy(cfg.display_buf_addr, cfg.backbuffer_addr, cfg.screen_bytes)
  mb_row_y = 0
  published = true
 end
 return rows_done, published
end

-- Pre-renders frame 0 into the backbuffer and display buffer so startup is tear-free.
function init_metaball()
 mb_row_y = 0
 mb_groups = nil
 mb_pool_cache, mb_pool_y0 = build_pool_cache(cfg.base_pool)
 bake_pool_buffer(mb_pool_cache, mb_pool_y0)
 step_metaball_pass(nil, function() return 0 end)
end

-- Advances metaball rows within CPU budget in off-screen RAM and blits the completed frame.
function draw_metaballs_budgeted(max_rows, budget_fn)
 local rows_done, published = step_metaball_pass(max_rows, budget_fn)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 return rows_done, published
end
