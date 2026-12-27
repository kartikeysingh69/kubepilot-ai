/* KubePilot AI status page - fetches /health and /tasks, auto-refreshes every 10s. */
const REFRESH_MS = 10000;

function setBadge(id, text, kind) {
  const el = document.getElementById(id);
  if (!el) return;
  el.textContent = text;
  el.className = "value " + (kind || "");
}

function setCount(status, count, total) {
  const countEl = document.getElementById("count-" + status);
  const barEl = document.getElementById("bar-" + status);
  if (countEl) countEl.textContent = String(count);
  if (barEl) barEl.style.width = total > 0 ? Math.round((count / total) * 100) + "%" : "0%";
}

async function refresh() {
  const updated = document.getElementById("last-updated");
  const totalEl = document.getElementById("task-total");

  // 1) API + DB health
  try {
    const res = await fetch("/health", { cache: "no-store" });
    const data = await res.json().catch(() => ({}));
    if (res.ok && data.status === "ok") {
      setBadge("api-status", "OK", "ok");
      setBadge("db-status", data.db === "ok" ? "OK" : "ERROR", data.db === "ok" ? "ok" : "bad");
    } else {
      setBadge("api-status", "DEGRADED", "bad");
      setBadge("db-status", "ERROR", "bad");
    }
  } catch (err) {
    setBadge("api-status", "UNREACHABLE", "bad");
    setBadge("db-status", "UNKNOWN", "bad");
  }

  // 2) Task counts
  try {
    const res = await fetch("/tasks", { cache: "no-store" });
    if (!res.ok) throw new Error("HTTP " + res.status);
    const tasks = await res.json();
    const total = tasks.length;
    const counts = { todo: 0, in_progress: 0, done: 0 };
    for (const task of tasks) {
      if (counts[task.status] !== undefined) counts[task.status] += 1;
    }
    if (totalEl) totalEl.textContent = String(total);
    setCount("todo", counts.todo, total);
    setCount("in-progress", counts.in_progress, total);
    setCount("done", counts.done, total);
  } catch (err) {
    if (totalEl) totalEl.textContent = "—";
    ["todo", "in-progress", "done"].forEach((s) => setCount(s, 0, 0));
  }

  if (updated) {
    updated.textContent = "last updated: " + new Date().toLocaleTimeString();
  }
}

refresh();
setInterval(refresh, REFRESH_MS);
