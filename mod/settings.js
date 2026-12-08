// Adapted from better-alerts (https://github.com/munza/herdr-mods), Apache-2.0. Changed for Herdr Notch.
// settings.js: a mod's preferences from the `settings` key of its installed
// mod.json, merged over the defaults its code ships with. Herdr reloads the
// mod when that file is saved, so an edit applies at once. Unknown keys and
// values of the wrong type are reported, never fatal.
import { readTextFile, appHome } from "herdr";

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

// Deep-merge `given` over `defaults`. The defaults define the keys and their
// types; a number is accepted for a string
// default. Anything else that does not fit is skipped and named in `problems`.
export function mergeSettings(defaults, given, problems = [], path = "") {
  const result = { ...defaults };
  if (!isObject(given)) {
    if (given !== undefined) problems.push(`${path || "settings"} must be an object`);
    return result;
  }
  for (const [key, value] of Object.entries(given)) {
    const name = path ? `${path}.${key}` : key;
    if (!(key in defaults)) {
      problems.push(`${name} is not a setting`);
      continue;
    }
    const current = defaults[key];
    if (isObject(current)) result[key] = mergeSettings(current, value, problems, name);
    else if (typeof value === typeof current || (typeof current === "string" && typeof value === "number"))
      result[key] = value;
    else problems.push(`${name} should be a ${typeof current}`);
  }
  return result;
}

// The merged settings for `name` plus a list of problems to show the person.
export async function loadSettings(name, defaults) {
  const problems = [];
  let given = {};
  try {
    const raw = await readTextFile(`${appHome()}/mods/${name}/mod.json`);
    given = JSON.parse(raw ?? "{}").settings ?? {};
  } catch (e) {
    problems.push(`mod.json could not be read: ${e.message}`);
  }
  return { settings: mergeSettings(defaults, given, problems), problems };
}
