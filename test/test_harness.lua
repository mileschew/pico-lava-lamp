-- test_harness: minimal assertion runner for headless pico-8
_t_passed = 0
_t_failed = 0
_t_err = nil

function _fail(msg)
 if _t_err == nil then
  _t_err = msg or "assertion failed"
 end
end

function assert_true(cond, msg)
 if not cond then
  _fail(msg or "expected true")
 end
end

function assert_eq(actual, expected, msg)
 if actual != expected then
  local detail = "expected " .. tostr(expected) .. ", got " .. tostr(actual)
  _fail(msg and (msg .. " (" .. detail .. ")") or detail)
 end
end

function assert_near(actual, expected, eps, msg)
 eps = eps or 0.0002
 if abs(actual - expected) > eps then
  local detail = "expected ~" .. tostr(expected) .. ", got " .. tostr(actual)
  _fail(msg and (msg .. " (" .. detail .. ")") or detail)
 end
end

function run_test(name, fn)
 _t_err = nil
 fn()
 if _t_err == nil then
  _t_passed += 1
  printh("PASS: " .. name)
 else
  _t_failed += 1
  printh("FAIL: " .. name .. " - " .. _t_err)
 end
end

function finish_tests()
 printh("SUMMARY: " .. _t_passed .. " passed, " .. _t_failed .. " failed")
 if _t_failed == 0 and _t_passed > 0 then
  printh("ALL TESTS PASSED")
 else
  printh("TESTS FAILED")
 end
end
