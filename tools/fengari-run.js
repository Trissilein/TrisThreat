// Shared harness: runs a Lua program in fengari, prints the Lua error and exits 1 on failure.
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(process.env.TRISTHREAT_FENGARI || "fengari");

module.exports = function run(program) {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  if (lauxlib.luaL_dostring(state, to_luastring(program)) !== lua.LUA_OK) {
    console.error(to_jsstring(lua.lua_tostring(state, -1)));
    process.exit(1);
  }
};
