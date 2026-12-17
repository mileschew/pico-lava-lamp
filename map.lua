-- map
function init_map()
    MAP_RES = 16
    MAP_SIZE = 128 / MAP_RES
    map = {}
    for i = 1, MAP_RES do
        map[i] = {}
        for j = 1, MAP_RES do
            local m = {
                pos = {
                    x = i * MAP_SIZE - MAP_SIZE,
                    y = j * MAP_SIZE - MAP_SIZE
                }
            }
            -- m.density = pattern(m.pos.x, m.pos.y)
            m.density = 0
            map[i][j] = m
        end
    end
end

function update_map()
    for i = 1, MAP_RES do
        for j = 1, MAP_RES do
            local d = 0
            local m = map[i][j]
            local d = 0
            for i, p in ipairs(particles) do
                local distX = p.pos.x - m.pos.x
                local distY = p.pos.y - m.pos.y
                local influence = smoothing(3, sqrt(distX^2 + distY^2))
                -- calc density
                d += p.density * influence
            end
            m.density = d
        end
    end
end

function draw_map()
    for i = 1, MAP_RES do
        for j = 1, MAP_RES do
            local x = map[i][j].pos.x
            local y = map[i][j].pos.y
            rect(x, y, x + MAP_SIZE - 1, y + MAP_SIZE - 1, density_color(map[i][j].density))
        end
    end
end