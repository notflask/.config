// Process list for Tinycast (Raycast extension API). Plain JavaScript, no build step.
const { createElement: h, useState, useEffect, useRef } = require("react");
const {
  List, ActionPanel, Action, Icon, Color, Alert, Toast, confirmAlert, showToast,
} = require("@raycast/api");
const { execFile } = require("node:child_process");
const os = require("node:os");

const REFRESH_MS = 4000;
const uid = os.userInfo().uid;

// Stopping these ends the login session or the whole system
const PROTECTED = new Set(["kernel_task", "launchd", "loginwindow", "WindowServer"]);

// UTF-8 keeps umlauts in paths, English keeps the decimal point in numbers
const env = { PATH: "/usr/bin:/bin:/usr/sbin:/sbin", LC_ALL: "en_US.UTF-8" };

const run = (file, args) =>
  new Promise((resolve) =>
    // lsof and ps exit with 1 when there is nothing to show: use what was printed
    execFile(file, args, { env, maxBuffer: 16 * 1024 * 1024 }, (_, stdout) => resolve(String(stdout ?? ""))),
  );

function parseProcesses(text) {
  const row = /^\s*(\d+)\s+(\d+)\s+(\d+)\s+([\d.]+)\s+(\d+)\s+(\S+\s+\S+\s+\S+\s+\S+\s+\S+)\s+(.+)$/;
  return text.split("\n").flatMap((line) => {
    const match = row.exec(line);
    if (!match) return [];
    const [, pid, ppid, owner, cpu, rss, started, path] = match;
    return {
      pid: Number(pid), ppid: Number(ppid), uid: Number(owner), cpu: Number(cpu),
      memory: Number(rss) * 1024, started, path,
      name: path.split("/").pop() || path,
      // The outermost app, so a helper shows which app it belongs to
      bundle: /^(\/.*?\.app)\//.exec(path)?.[1],
    };
  });
}

// lsof -F prints "p<pid>" and then one "n<address>:<port>" per open port
function parsePorts(text) {
  const ports = new Map();
  let pid;
  for (const line of text.split("\n")) {
    if (line[0] === "p") pid = Number(line.slice(1));
    const port = line[0] === "n" && /:(\d+)$/.exec(line)?.[1];
    if (port) ports.set(pid, [...new Set([...(ports.get(pid) ?? []), port])]);
  }
  return ports;
}

async function loadProcesses() {
  const [processes, ports] = await Promise.all([
    run("/bin/ps", ["-axo", "pid=,ppid=,uid=,%cpu=,rss=,lstart=,comm="]),
    run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpn"]),
  ]);
  const open = parsePorts(ports);
  return parseProcesses(processes)
    .filter((p) => p.path !== "/bin/ps" && p.path !== "/usr/sbin/lsof")
    .map((p) => ({ ...p, ports: open.get(p.pid) ?? [] }));
}

const SORT = {
  cpu: (a, b) => b.cpu - a.cpu || b.memory - a.memory,
  memory: (a, b) => b.memory - a.memory,
  name: (a, b) => a.name.localeCompare(b.name) || a.pid - b.pid,
};

// A PID is reused after its process ends, so the start time is part of the identity
const keyOf = (p) => `${p.pid}/${p.started}`;

const formatMemory = (bytes) =>
  bytes >= 1024 ** 3 ? `${(bytes / 1024 ** 3).toFixed(1)} GB` : `${Math.round(bytes / 1024 ** 2)} MB`;

const appName = (p) => p.bundle?.split("/").pop().replace(/\.app$/, "");

async function stop(p, force, reload) {
  if (p.pid <= 1 || PROTECTED.has(p.name)) {
    return showToast({ style: Toast.Style.Failure, title: `${p.name} is protected`, message: "macOS needs it" });
  }
  if (p.uid !== uid) {
    return showToast({ style: Toast.Style.Failure, title: `${p.name} belongs to the system` });
  }
  const confirmed = await confirmAlert({
    title: `${force ? "Force quit" : "Quit"} ${p.name}?`,
    message: `PID ${p.pid}. Unsaved work may be lost.`,
    primaryAction: { title: force ? "Force Quit" : "Quit", style: Alert.ActionStyle.Destructive },
  });
  if (!confirmed) return;

  const started = async () =>
    (await run("/bin/ps", ["-o", "lstart=", "-p", String(p.pid)])).trim().replace(/\s+/g, " ");
  const expected = p.started.replace(/\s+/g, " ");
  if ((await started()) !== expected) {
    await showToast({ title: `${p.name} had already ended` });
    return reload();
  }
  try {
    process.kill(p.pid, force ? "SIGKILL" : "SIGTERM");
  } catch (error) {
    return showToast({ style: Toast.Style.Failure, title: `Could not stop ${p.name}`, message: error.message });
  }
  await new Promise((resolve) => setTimeout(resolve, 1000));
  if ((await started()) === expected) {
    await showToast({ style: Toast.Style.Failure, title: `${p.name} is still running`, message: "Try Force Quit" });
  } else {
    await showToast({ style: Toast.Style.Success, title: `${p.name} stopped` });
  }
  return reload();
}

function ProcessDetail({ process: p, parent, command }) {
  const { Label, Separator } = List.Item.Detail.Metadata;
  const label = (title, text) => h(Label, { key: title, title, text: String(text) });
  return h(List.Item.Detail, {
    markdown: command ? "```\n" + command.replaceAll("```", "'''") + "\n```" : undefined,
    metadata: h(List.Item.Detail.Metadata, null,
      label("CPU", `${p.cpu.toFixed(1)} %`),
      label("Memory", formatMemory(p.memory)),
      p.ports.length ? label("Ports", p.ports.join(", ")) : null,
      h(Separator, { key: "line" }),
      label("PID", p.pid),
      label("Started by", parent ? `${parent.name} (${parent.pid})` : p.ppid),
      label("Owner", p.uid === uid ? "You" : p.uid === 0 ? "root" : `System (${p.uid})`),
      label("Running since", p.started),
      label("Path", p.path)),
  });
}

function Processes() {
  const [processes, setProcesses] = useState([]);
  const [loading, setLoading] = useState(true);
  const [sort, setSort] = useState("cpu");
  const [showDetail, setShowDetail] = useState(false);
  const [selected, setSelected] = useState(null);
  const [command, setCommand] = useState({});
  const sortRef = useRef("cpu");
  const busy = useRef(false);

  // Background updates keep the order, so a row never moves away under the cursor
  const load = async (resort) => {
    if (busy.current && !resort) return;
    busy.current = true;
    const fresh = await loadProcesses();
    busy.current = false;
    setProcesses((current) => {
      if (resort || !current.length) return [...fresh].sort(SORT[sortRef.current]);
      const left = new Map(fresh.map((p) => [keyOf(p), p]));
      const kept = current.flatMap((old) => {
        const now = left.get(keyOf(old));
        left.delete(keyOf(old));
        return now ?? [];
      });
      return [...kept, ...left.values()];
    });
    setLoading(false);
  };
  const reload = () => load(true);

  useEffect(() => {
    load(true);
    const timer = setInterval(() => load(false), REFRESH_MS);
    return () => clearInterval(timer);
  }, []);

  const selectedPid = selected?.split("/")[0];
  useEffect(() => {
    if (!showDetail || !selectedPid) return;
    let current = true;
    run("/bin/ps", ["-ww", "-o", "args=", "-p", selectedPid]).then((text) => {
      if (current) setCommand({ key: selected, text: text.trim() });
    });
    return () => { current = false; };
  }, [showDetail, selected]);

  const changeSort = (value) => {
    sortRef.current = value;
    setSort(value);
    setProcesses((current) => [...current].sort(SORT[value]));
  };

  const byPid = new Map(processes.map((p) => [p.pid, p]));

  const item = (p) => {
    const app = appName(p);
    const key = keyOf(p);
    return h(List.Item, {
      key, id: key,
      title: p.name,
      subtitle: app && app !== p.name ? app : undefined,
      icon: p.bundle ? { fileIcon: p.bundle } : { source: Icon.Terminal, tintColor: Color.SecondaryText },
      keywords: [String(p.pid), ...p.ports.flatMap((port) => [port, `:${port}`]), ...(app ? [app] : [])],
      accessories: [
        ...(p.ports.length && !showDetail ? [{ tag: `:${p.ports[0]}${p.ports.length > 1 ? " +" : ""}` }] : []),
        { text: { value: `${p.cpu.toFixed(1)} %`, color: p.cpu >= 80 ? Color.Red : p.cpu >= 25 ? Color.Orange : Color.SecondaryText } },
        ...(showDetail ? [] : [{ text: formatMemory(p.memory) }]),
      ],
      detail: showDetail && key === selected
        ? h(ProcessDetail, { process: p, parent: byPid.get(p.ppid), command: command.key === key ? command.text : "" })
        : undefined,
      actions: h(ActionPanel, null,
        h(Action, { title: "Quit Process", icon: Icon.XMarkCircle, onAction: () => stop(p, false, reload) }),
        h(Action, {
          title: "Force Quit Process", icon: Icon.ExclamationMark, style: Action.Style.Destructive,
          shortcut: { modifiers: ["cmd"], key: "return" }, onAction: () => stop(p, true, reload),
        }),
        h(Action, {
          title: showDetail ? "Hide Details" : "Show Details", icon: Icon.Sidebar,
          shortcut: { modifiers: ["cmd"], key: "d" }, onAction: () => setShowDetail(!showDetail),
        }),
        h(Action, { title: "Refresh", icon: Icon.ArrowClockwise, shortcut: { modifiers: ["cmd"], key: "r" }, onAction: reload }),
        h(Action.CopyToClipboard, { title: "Copy PID", content: String(p.pid), shortcut: { modifiers: ["cmd", "shift"], key: "c" } }),
        p.path.startsWith("/") ? h(Action.ShowInFinder, { path: p.bundle ?? p.path, shortcut: { modifiers: ["cmd", "shift"], key: "f" } }) : null),
    });
  };

  return h(List, {
    isLoading: loading,
    isShowingDetail: showDetail,
    searchBarPlaceholder: "Name, PID or :port",
    onSelectionChange: setSelected,
    searchBarAccessory: h(List.Dropdown, { tooltip: "Sort by", value: sort, onChange: changeSort },
      h(List.Dropdown.Item, { title: "CPU", value: "cpu" }),
      h(List.Dropdown.Item, { title: "Memory", value: "memory" }),
      h(List.Dropdown.Item, { title: "Name", value: "name" })),
  }, h(List.Section, { title: "Processes", subtitle: String(processes.length) }, processes.map(item)));
}

module.exports = { default: Processes };
