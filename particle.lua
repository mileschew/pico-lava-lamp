-- particle
function init_particles()
    PART_RADIUS = 2
    GRAVITY = 0.01
    DAMPING = 0.1

    local particle_count = 5
    particles = {}
    -- particle_grid(particle_count)
    particle_random(particle_count)
end

function particle_random(particle_count)
    for i = 1, particle_count do
        local velx = (rnd()-0.5)
        local vely = 0
        local p = {
            active = true,
            pos = {
                x = rnd(128),
                y = rnd(128)
            },
            vel = {
                -- x = i - (particle_count / 2),
                x = velx,
                -- x = 0,
                y = vely,
                -- y = 0
                mag = 0
            },
            temp = 0,
            tempD = 0
        }
        particles[i] = p
    end
end

function particle_grid(particle_count)
    for i = 0, particle_count do
        for j = 1, particle_count do
            local spread = 4
            local p = {
                active = true,
                pos = {
                    x = (1 + i) * spread + 50,
                    y = j * spread + 50
                },
                vel = {
                    x = i - (particle_count / 2),
                    y = -3
                },
                temp = 0
            }
            particles[(i * particle_count) + j] = p
        end
    end
end

function update_particles()
    for i, p in ipairs(particles) do
        -- update x
        local newX = mid(0, p.pos.x + p.vel.x, 128)
        if newX == 0 or newX == 128 then
            p.vel.x = p.vel.x * -DAMPING
        end
        p.pos.x = newX

        -- update y
        p.vel.y += GRAVITY + p.tempD
        -- p.temp
        local newY = mid(1, p.pos.y + p.vel.y + p.temp, 128)
        -- if newY == 1 or newY == 128 then
        if newY == 128 then
            p.vel.y = p.vel.y * -DAMPING
        end
        p.pos.y = newY
        p.tempD = temp_change(newY)

        -- p.vel.mag = sqrt(p.vel.x^2 + p.vel.y^2)
    end
end

function temp_change(y)
    if y > 120 then
        return -0.05
    else
        return 0
    end
end

function draw_particles()
    for i, p in ipairs(particles) do
        local pos = p.pos
        circ(pos.x, pos.y, 5, density_color(p.vel.mag))
        print(p.vel.y, pos.x, pos.y)
        -- rect(pos.x - PART_RADIUS, pos.y - PART_RADIUS, pos.x + PART_RADIUS, pos.y + PART_RADIUS, 8)
    end
end