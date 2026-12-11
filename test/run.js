// Runs the addon tests: syntax check of every addon file (Lua 5.1, as in the client), then each
// *_test.lua in its own Lua VM (fengari, Lua 5.3) with the WoW mock from wow.lua.
//   node run.js            all tests
//   node run.js tracker    only test files whose name contains "tracker"
"use strict";
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");

const testDir = __dirname;
const addonDir = path.join(testDir, "..", "Lootalyzer");
const filter = process.argv[2];
let failed = 0;

// Addon files in load order, as listed in the TOC.
const toc = fs.readFileSync(path.join(addonDir, "Lootalyzer.toc"), "utf8");
const addonFiles = toc
  .split(/\r?\n/)
  .map((line) => line.trim())
  .filter((line) => line && !line.startsWith("#"));

console.log("Syntax (Lua 5.1)");
for (const file of addonFiles) {
  try {
    luaparse.parse(fs.readFileSync(path.join(addonDir, file), "utf8"), { luaVersion: "5.1" });
    console.log(`  ok    ${file}`);
  } catch (error) {
    failed++;
    console.log(`  FAIL  ${file}: ${error.message}`);
  }
}

function setGlobal(L, name, value) {
  lua.lua_pushstring(L, to_luastring(value));
  lua.lua_setglobal(L, to_luastring(name));
}

const tests = fs
  .readdirSync(testDir)
  .filter((name) => name.endsWith("_test.lua") && (!filter || name.includes(filter)))
  .sort();

for (const name of tests) {
  console.log(`\n${name}`);
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  setGlobal(L, "TEST_DIR", testDir);
  setGlobal(L, "ADDON_DIR", addonDir);
  setGlobal(L, "ADDON_FILES", addonFiles.join(";"));
  if (lauxlib.luaL_dofile(L, to_luastring(path.join(testDir, name))) !== 0) {
    failed++;
    console.log(`  ERROR ${lua.lua_tojsstring(L, -1)}`);
    continue;
  }
  lua.lua_getglobal(L, to_luastring("TEST_FAILURES"));
  failed += lua.lua_tointeger(L, -1);
}

console.log(failed ? `\n${failed} failed` : "\nall passed");
process.exitCode = failed ? 1 : 0;
