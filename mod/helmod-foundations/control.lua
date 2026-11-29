-- No runtime script: everything happens at data stage (data-final-fixes.lua). The tests load only when the
-- factorio-test mod is active, never in a normal game.

if script.active_mods["factorio-test"] then
  require("__factorio-test__/init")({ "tests/foundations" })
end
