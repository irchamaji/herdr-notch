// Adapted from better-alerts (https://github.com/munza/herdr-mods), Apache-2.0. Changed for Herdr Notch.
// Notch Alerts: notch-alerts' detection, delivered to HerdrNotch.app (a panel at the Mac notch).
// macOS only. It draws nothing, so a layout runs it as an empty floating block.
import { View, div } from "gpui-kit";
import { agents, checking, exec, focused, hc, setBadge, terminals, window } from "herdr";
import { loadSettings } from "./settings.js";
import { changes } from "./track.js";
import { agentName, message, tab } from "./words.js";

// Preferences a person may change in the installed mod.json under `settings`.
const DEFAULT_SETTINGS = { alerts: { blocked: true, done: true } };

const CHECK_MS = 500;
// How much of an agent's screen and history is read for its question or reply.
const SCREEN_LINES = 80;

// $@ is HerdrNotch's own argument list; open returns once the app is launched.
const NOTCH = `exec open -g -n "$HOME/Applications/HerdrNotch.app" --args "$@"`;

// You're looking at an agent when Herdr is the active window and its tab is the shown one.
function looking(agent) {
  if (!window()?.active) return false;
  return focused()?.tab === agent.tab;
}

class NotchAlerts extends View {
  init(_props, cx) {
    if (checking()) return;
    this.settings = DEFAULT_SETTINGS;
    this.warned = false;
    this.platform = window()?.platform;
    if (this.platform !== "macos") return;
    const current = agents();
    this.memory = { seen: new Map(current.map((a) => [a.address, a.status])), posted: new Set() };
    this.updateBadge(current, new Set(terminals().filter((t) => t?.parent).map((t) => t.address)));
    cx.spawn(async (cx) => {
      const { settings, problems } = await loadSettings("notch-alerts", DEFAULT_SETTINGS);
      this.settings = settings;
      for (const problem of problems) console.warn(`notch-alerts mod.json settings: ${problem}`);
      cx.notify();
    });
    cx.timer.every(CHECK_MS, () => this.check());
  }

  // Posts what is new and takes back what no longer applies; track.js decides which.
  check() {
    const current = agents();
    const subAgents = new Set(terminals().filter((t) => t?.parent).map((t) => t.address));
    this.updateBadge(current, subAgents);
    const { post, clear } = changes(this.memory, current, subAgents, this.settings.alerts, looking);
    const stamp = String(Date.now());
    for (const agent of post) this.post(agent, stamp);
    for (const address of clear) this.send(["clear", address, stamp]);
  }

  updateBadge(current, subAgents) {
    const blocked = current.filter((a) => a.status === "blocked" && !subAgents.has(a.address)).length;
    const badge = blocked ? String(blocked) : null;
    if (badge === this.badge) return;
    this.badge = badge;
    setBadge(badge);
  }

  // The agent's screen and recent history, or nothing when it can't be read.
  async screen(address) {
    try {
      const read = await hc(["read", address, "--lines", String(SCREEN_LINES)]);
      return read?.code === 0 ? read.stdout : "";
    } catch {
      return "";
    }
  }

  async post(agent, stamp) {
    const { address, status } = agent;
    const said = message(agent, await this.screen(address)) ?? "";
    // It moved on while its screen was being read.
    if (this.memory.seen.get(address) !== status) return;
    const space = (agent.space_name ?? "").trim();
    await this.send(["post", status, agentName(agent), space, tab(agent), said, address, stamp]);
  }

  // Warns once if the app can't be reached, e.g. when it isn't installed.
  async send(args) {
    let problem;
    try {
      const run = await exec("sh", ["-c", NOTCH, "sh", ...args]);
      if (run.code !== 0) problem = run.stderr.trim() || `exit code ${run.code}`;
    } catch (error) {
      problem = String(error);
    }
    if (!problem || this.warned) return;
    this.warned = true;
    console.warn(`notch-alerts: couldn't reach HerdrNotch: ${problem}`);
  }

  render() {
    return div();
  }
}

export default NotchAlerts;
