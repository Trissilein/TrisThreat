const fs = require("fs");
const path = require("path");
const run = require("./fengari-run");

const root = path.resolve(__dirname, "..");
const core = fs.readFileSync(path.join(root, "Core.lua"), "utf8").replace(
  /^local addonName, ns = \.\.\.$/m,
  "local addonName, ns = 'TrisThreat', addonNamespace",
);
const checks = fs.readFileSync(path.join(__dirname, "Test-Core.lua"), "utf8");
const program = ["local addonNamespace = {}", "local ns = addonNamespace", core, checks].join("\n");

run(program);
