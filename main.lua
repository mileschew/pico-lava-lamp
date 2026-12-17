-- main
function _init()
    init_map()
    init_particles()
end

function _update()
    -- update_map()
    update_particles()
end

function _draw()
    cls()
    -- draw_map()
    draw_particles()
end

-- util
function log(msg)
    printh(msg, "log.txt")
end

function check_offscreen(entity)
    if (entity.y < -10) or (entity.y > 130) then
        entity.active = false
    end
end

function density_color(d)
    local c = 8
    if d < 0.3 then
        c = 3
    elseif d < 0.7 then
        c = 11
    elseif d < 1.3 then
        c = 10
    elseif d < 2 then
        c = 9
    end
    return c
end

function smoothing(radius, dist)
    local v = 3.14 * radius ^ 8 / 4
    local x = max(0, radius - dist)
    return x * x * x / v
end

function pattern(x, y)
    return ((x + y) % 80) / 20
end