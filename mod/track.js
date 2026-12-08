// Which agents to post and which to take back, from how statuses changed since the last look.
// Nothing here touches Herdr, so the tests run it as it is.
const BUSY = new Set(["working", "blocked"]);

// `memory` holds `seen` (address to status) and `posted` (addresses with an alert out), and is
// updated. A new agent's first status counts; a sub-agent posts nothing, since its parent speaks
// for it.
export function changes(memory, current, subAgents, alerts, looking) {
  const post = [];
  const clear = [];
  const live = new Set();
  for (const a of current) {
    live.add(a.address);
    const before = memory.seen.get(a.address);
    memory.seen.set(a.address, a.status);
    if (before === a.status) continue;
    // Only needs-you and finished have a setting, so this also skips every other status.
    const wanted = !subAgents.has(a.address) && alerts[a.status] &&
      !(a.status === "done" && (!BUSY.has(before) || looking(a)));
    if (wanted) {
      memory.posted.add(a.address);
      post.push(a);
    } else if (memory.posted.delete(a.address)) {
      clear.push(a.address);
    }
  }
  for (const address of memory.seen.keys()) {
    if (live.has(address)) continue;
    memory.seen.delete(address);
    if (memory.posted.delete(address)) clear.push(address);
  }
  return { post, clear };
}
