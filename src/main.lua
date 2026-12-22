-- main entry point
function _init()
 init_debug()
 init_physics()
 init_metaball()
end

function _update()
 update_debug()
 update_physics()
end

function _draw()
 draw_metaballs_budgeted()
 draw_debug()
end
