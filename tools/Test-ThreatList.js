const fs = require("fs");
const path = require("path");
const run = require("./fengari-run");

const root = path.resolve(__dirname, "..");
// Only what the threat list needs: locale, settings, log, art helpers, the list itself.
const files = ["Locales/enUS.lua", "Core.lua", "LogStore.lua", "Element.lua", "ThreatList.lua"];
const modules = files.map((f) => "function(...)\n" + fs.readFileSync(path.join(root, f), "utf8") + "\nend").join(",\n");
const checks = fs.readFileSync(path.join(__dirname, "Test-ThreatList.lua"), "utf8");
const program = ["ns = {}", "MODULES = {" + modules + "}", checks].join("\n");

run(program);
