// Runs inside the test VM under `osascript -l JavaScript`. Drives one app through System Events (Accessibility).
// Usage: ax.js tree <process> | click <process> <identifier-or-title> | key <combo> | type <text>
const KEY_CODES = {
  a: 0, s: 1, d: 2, f: 3, h: 4, g: 5, z: 6, x: 7, c: 8, v: 9, b: 11, q: 12, w: 13, e: 14, r: 15, y: 16, t: 17,
  "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
  "]": 30, o: 31, u: 32, "[": 33, i: 34, p: 35, l: 37, j: 38, "'": 39, k: 40, ";": 41, "\\": 42, ",": 43,
  "/": 44, n: 45, m: 46, ".": 47, "`": 50,
  return: 36, enter: 36, tab: 48, space: 49, delete: 51, backspace: 51, esc: 53, escape: 53,
  left: 123, right: 124, down: 125, up: 126,
};
const MODIFIERS = { cmd: "command down", command: "command down", opt: "option down", option: "option down",
  alt: "option down", shift: "shift down", ctrl: "control down", control: "control down" };

function attribute(element, name) {
  try { return element.attributes.byName(name).value(); } catch (error) { return null; }
}

function describe(element) {
  const text = (value) => (value === null || value === undefined ? "" : String(value));
  let frame = "";
  try {
    const position = element.position();
    const size = element.size();
    frame = `@${position[0]},${position[1]} ${size[0]}x${size[1]}`;
  } catch (error) { /* an element without a frame */ }
  return {
    role: text(attribute(element, "AXRole")),
    id: text(attribute(element, "AXIdentifier")),
    title: text(attribute(element, "AXTitle")) || text(attribute(element, "AXDescription")),
    value: text(attribute(element, "AXValue")).slice(0, 80),
    frame,
  };
}

function walk(element, depth, visit) {
  // One odd element (a value System Events cannot convert) must not end the whole walk.
  let keepGoing = true;
  try { keepGoing = visit(element, depth); } catch (error) { keepGoing = true; }
  if (keepGoing === false) return false;
  let children = [];
  try { children = element.uiElements(); } catch (error) { /* a leaf */ }
  for (const child of children) if (walk(child, depth + 1, visit) === false) return false;
  return true;
}

function windowsOf(systemEvents, name) {
  const matches = systemEvents.processes.whose({ name: name });
  if (matches.length === 0) throw new Error(`no running process named "${name}"`);
  try { return matches[0].windows(); } catch (error) { return []; }
}

function run(argv) {
  const systemEvents = Application("System Events");
  const [command, first, second] = argv;
  if (command === "tree") {
    const lines = [];
    for (const window of windowsOf(systemEvents, first)) {
      walk(window, 0, (element, depth) => {
        const d = describe(element);
        lines.push("  ".repeat(depth) + [d.role, d.id && `#${d.id}`, d.title && JSON.stringify(d.title),
          d.value && `=${JSON.stringify(d.value)}`, d.frame].filter(Boolean).join(" "));
      });
    }
    return lines.length ? lines.join("\n") : `"${first}" has no windows`;
  }
  if (command === "click") {
    let found = null;
    for (const window of windowsOf(systemEvents, first)) {
      walk(window, 0, (element) => {
        const d = describe(element);
        if (d.id === second || d.title === second) { found = element; return false; }
        return true;
      });
      if (found) break;
    }
    if (!found) throw new Error(`no element with identifier or title "${second}" in "${first}"`);
    try { found.actions.byName("AXPress").perform(); } catch (error) { found.click(); }
    return `clicked ${JSON.stringify(describe(found))}`;
  }
  if (command === "key") {
    const parts = first.toLowerCase().split("+");
    const key = parts.pop();
    const using = parts.map((part) => {
      if (!MODIFIERS[part]) throw new Error(`unknown modifier "${part}"`);
      return MODIFIERS[part];
    });
    if (!(key in KEY_CODES)) throw new Error(`unknown key "${key}"`);
    systemEvents.keyCode(KEY_CODES[key], { using: using });
    return `pressed ${first}`;
  }
  if (command === "type") {
    systemEvents.keystroke(first);
    return `typed ${first.length} characters`;
  }
  throw new Error("usage: tree <process> | click <process> <identifier-or-title> | key <combo> | type <text>");
}
