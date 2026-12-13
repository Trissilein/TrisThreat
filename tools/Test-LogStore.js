const fs = require("fs");
const path = require("path");
const run = require("./fengari-run");

const root = path.resolve(__dirname, "..");
const load = (name) => fs.readFileSync(path.join(root, name), "utf8").replace(
  /^local addonName, ns = \.\.\.$/m, "local addonName, ns = addonName, addonNamespace");
const program = [
  "local addonName = 'Test'",
  "local addonNamespace = {}",
  "local ns = addonNamespace",
  "do", load("LogStore.lua"), "end",
  fs.readFileSync(path.join(__dirname, "Test-LogStore.lua"), "utf8"),
].join("\n");

run(program);
