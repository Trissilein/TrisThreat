const fs = require("fs");
const path = require("path");
const run = require("./fengari-run");

const root = path.resolve(__dirname, "..");
const files = fs.readFileSync(path.join(root, "TrisThreat_Camelot.toc"), "utf8")
  .split(/\r?\n/).filter((line) => /^(?!Libs\/)[^#].*\.lua$/.test(line));
// Each addon file becomes a function(addonName, ns) so `local x, ns = ...` works as in the game.
const modules = files.map((f) => "function(...)\n" + fs.readFileSync(path.join(root, f), "utf8") + "\nend").join(",\n");
const checks = fs.readFileSync(path.join(__dirname, "Test-Smoke.lua"), "utf8");
const program = ["ns = {}", "MODULES = {" + modules + "}", "LibStub = nil", checks].join("\n");

run(program);
