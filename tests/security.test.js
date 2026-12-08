const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");

const root = path.join(__dirname, "..");
const helper = fs.readFileSync(path.join(root, "EnableDevTools.ps1"), "utf8");
const readmes = [
  fs.readFileSync(path.join(root, "README.md"), "utf8"),
  fs.readFileSync(path.join(root, "README.fa.md"), "utf8"),
];

assert.match(helper, /SupportsShouldProcess\s*=\s*\$true/i);
assert.match(helper, /ConvertFrom-Json/i);
assert.match(helper, /\$settings\[\$flagName\]\s+-is\s+\[bool\]/i, "The DevTools flag must be checked as a Boolean");
assert.match(helper, /ConvertTo-Json\s+-Depth\s+100/i);
assert.match(helper, /System\.IO\.File\]::Replace/i);
assert.match(helper, /System\.IO\.File\]::Replace\(\$tempPath,\s*\$SettingsPath,\s*\$backupPath\)/i);
assert.match(helper, /backup\./i);
assert.match(helper, /SettingsPath/i);
assert.doesNotMatch(helper, /\bStop-Process\b/i);
assert.doesNotMatch(helper, /\bStart-Process\b/i);
assert.doesNotMatch(helper, /\bInvoke-Expression\b/i);
assert.doesNotMatch(helper, /\biex\s*\(/i);
assert.doesNotMatch(helper, /\bSet-Content\b/i);


const workflowsDir = path.join(root, ".github", "workflows");
const workflowFiles = fs.readdirSync(workflowsDir).filter((name) => /\\.ya?ml$/i.test(name));
const tagTriggeredWorkflows = workflowFiles.filter((name) => {
  const workflow = fs.readFileSync(path.join(workflowsDir, name), "utf8");
  return /^\\s{2}push:\\s*\\r?\\n\\s{4}tags:\\s*\\r?\\n\\s{6}-\\s*['"]?v\\*['"]?\\s*$/m.test(workflow);
});

assert.deepEqual(
  tagTriggeredWorkflows.sort(),
  ["release.yml"],
  "Only release.yml may create or update releases for version tags",
);

const releaseWorkflow = fs.readFileSync(path.join(workflowsDir, "release.yml"), "utf8");
assert.match(releaseWorkflow, /^\\s{4}permissions:\\s*\\r?\\n\\s{6}contents:\\s*write\\s*$/m);
assert.match(releaseWorkflow, /generate_release_notes:\\s*true/i);

for (const readme of readmes) {
  assert.doesNotMatch(readme, /powershell[^\n]*iex\s*\(\s*iwr/i, "README must not recommend remote PowerShell execution");
  assert.match(readme, /-WhatIf/, "README must document preview mode");
  assert.match(readme, /SettingsPath/, "README must document custom settings paths");
}

console.log("security.test.js: PASS");
