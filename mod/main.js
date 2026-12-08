// Notch Alerts: notch-alerts' detection, delivered to HerdrNotch.app (a panel at the Mac notch).
// macOS only. It draws nothing, so a layout runs it as an empty floating block.
import { View, div } from "gpui-kit";
import { agents, checking, exec, focused, hc, setBadge, terminals, window } from "herdr";
import { loadSettings } from "./settings.js";
import { agentName, message, tab } from "./words.js";

// Preferences a person may change in the installed mod.json under `settings`.
const DEFAULT_SETTINGS = { alerts: { blocked: true, done: true } };

const BUSY = new Set(["working", "blocked"]);
const CHECK_MS = 500;
// How much of an agent's screen and history is read for its question or reply.
const SCREEN_LINES = 80;

// $@ is HerdrNotch's own argument list; open returns once the app is launched.
const NOTCH = `exec open -g -n "$HOME/Applications/HerdrNotch.app" --args post "$@"`;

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
    this.seen = new Map(current.map((a) => [a.address, a.status]));
    this.updateBadge(current, new Set(terminals().filter((t) => t?.parent).map((t) => t.address)));
    cx.spawn(async (cx) => {
      const { settings, problems } = await loadSettings("notch-alerts", DEFAULT_SETTINGS);
      this.settings = settings;
      for (const problem of problems) console.warn(`notch-alerts mod.json settings: ${problem}`);
      cx.notify();
    });
    cx.timer.every(CHECK_MS, () => this.check());
  }

  // Posts for each agent whose status changed since the last look, including a new agent's
  // first one. Agents already there when it starts count as seen, and a sub-agent posts
  // nothing, since its parent speaks for it.
  check() {
    const current = agents();
    const subAgents = new Set(terminals().filter((t) => t?.parent).map((t) => t.address));
    this.updateBadge(current, subAgents);
    const live = new Set();
    for (const a of current) {
      live.add(a.address);
      const before = this.seen.get(a.address);
      this.seen.set(a.address, a.status);
      if (before === a.status || subAgents.has(a.address)) continue;
      // Only needs-you and finished have a setting, so this also skips every other status.
      if (!this.settings.alerts[a.status]) continue;
      if (a.status === "done" && (!BUSY.has(before) || looking(a))) continue;
      this.post(a);
    }
    for (const address of this.seen.keys()) if (!live.has(address)) this.seen.delete(address);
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

  async post(agent) {
    const said = message(agent, await this.screen(agent.address)) ?? "";
    const space = (agent.space_name ?? "").trim();
    try {
      await exec("sh", ["-c", NOTCH, "sh", agent.status, agentName(agent), space, tab(agent), said, agent.address]);
    } catch (error) {
      if (this.warned) return;
      this.warned = true;
      console.warn(`notch-alerts: couldn't post a notification: ${error}`);
    }
  }

  render() {
    return div();
  }
}

export default NotchAlerts;
