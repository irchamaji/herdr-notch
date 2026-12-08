import assert from "node:assert/strict";
import { test } from "node:test";
import { changes } from "../mod/track.js";
import { question, result, tab } from "../mod/words.js";

test("question is the lowest line ending in ?", () => {
  const screen = "Is this old?\n│ Do you want to make this edit? │\n❯ 1. Yes\n  2. No";
  assert.equal(question(screen), "Do you want to make this edit?");
  assert.equal(question("no question here"), null);
});

test("result is how the last reply began, without tool calls and status bar", () => {
  const screen = [
    "❯ fix the login form",
    "⏺ Bash(npm test)",
    "  ⎿ ok",
    "",
    "⏺ I fixed the validation.",
    "  Two tests added.",
    "",
    "✻ Worked for 12s",
    "───────────",
    "❯ ",
    "  ⏵⏵ auto mode on (shift+tab to cycle)",
  ].join("\n");
  assert.equal(result(screen), "I fixed the validation. Two tests added.");
  assert.equal(result(""), null);
});

test("a long reply is cut at a word", () => {
  const text = result(`⏺ ${"word ".repeat(60)}`);
  assert.ok(text.length <= 140 && text.endsWith("word…"), text);
});

test("tab is left out when it adds nothing", () => {
  assert.equal(tab({ tab_name: "2", space_name: "x" }), "");
  assert.equal(tab({ tab_name: "x", space_name: "x" }), "");
  assert.equal(tab({ tab_name: "login", space_name: "x" }), "login");
});

function run(statuses, { looking = false, subAgent = false } = {}) {
  const memory = { seen: new Map([["a", statuses[0]]]), posted: new Set() };
  return statuses.slice(1).map((status) => {
    const current = status ? [{ address: "a", status }] : [];
    const { post, clear } = changes(memory, current, new Set(subAgent ? ["a"] : []),
      { blocked: true, done: true }, () => looking);
    return [...post.map((a) => a.status), ...clear.map(() => "clear")].join();
  });
}

test("an answered or seen alert is taken back", () => {
  assert.deepEqual(run(["working", "blocked", "working"]), ["blocked", "clear"]);
  assert.deepEqual(run(["working", "done", "idle"]), ["done", "clear"]);
  assert.deepEqual(run(["working", "blocked", null]), ["blocked", "clear"]);
  assert.deepEqual(run(["working", "blocked", "done"], { looking: true }), ["blocked", "clear"]);
});

test("nothing is posted for a sub-agent, an unchanged status, or done out of idle", () => {
  assert.deepEqual(run(["working", "blocked"], { subAgent: true }), [""]);
  assert.deepEqual(run(["blocked", "blocked"]), [""]);
  assert.deepEqual(run(["idle", "done"]), [""]);
});
