-- main entry point
function _init()
 init_debug()
 init_physics()
end

function _update()
 update_debug()
 update_physics()
end

function _draw()
 cls(cfg.bg_col)
 draw_clusters()
 draw_debug()
end
