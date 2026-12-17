-- debug: overlay, logging, and playtest tuning controls
debug_enabled = true

function init_debug()
 debug_enabled = cfg.debug_default
end

function update_debug()
end

function draw_debug()
end

function log(msg)
 printh(msg, "log.txt")
end
