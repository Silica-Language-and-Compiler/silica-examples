// The to-do app: everything here talks to the Silica server's JSON API.
//
//   GET    /api/todos             the list, newest first
//   POST   /api/todos             body: the title as plain text
//   POST   /api/todos/<id>/toggle
//   DELETE /api/todos/<id>
//   GET    /api/stats             cache, site and database counters

const list = document.getElementById("todos");
const empty = document.getElementById("empty");
const form = document.getElementById("new-todo");
const title = document.getElementById("title");
const stats = document.getElementById("stats");

async function api(method, path, body) {
  const res = await fetch(path, { method, body });
  if (!res.ok) throw new Error(`${method} ${path}: ${res.status}`);
  return res.status === 204 ? null : res.json();
}

function render(todos) {
  list.replaceChildren(...todos.map(item));
  list.hidden = todos.length === 0;
  empty.hidden = todos.length !== 0;
}

function item(todo) {
  const li = document.createElement("li");
  li.className = todo.done ? "done" : "";

  const box = document.createElement("input");
  box.type = "checkbox";
  box.checked = todo.done;
  box.id = `todo-${todo.id}`;
  box.addEventListener("change", () => change("POST", `/api/todos/${todo.id}/toggle`));

  const label = document.createElement("label");
  label.htmlFor = box.id;
  label.textContent = todo.title;

  const del = document.createElement("button");
  del.className = "delete";
  del.title = "Delete";
  del.textContent = "×";
  del.addEventListener("click", () => change("DELETE", `/api/todos/${todo.id}`));

  li.append(box, label, del);
  return li;
}

async function change(method, path, body) {
  await api(method, path, body);
  await refresh();
}

async function refresh() {
  render(await api("GET", "/api/todos"));
  showStats(await api("GET", "/api/stats"));
}

function showStats(s) {
  const rows = [
    ["uptime", `${(s.uptime_ms / 1000).toFixed(1)} s`],
    ["pages cached", `${s.cache.pages} (${s.cache.bytes} bytes)`],
    ["cache hits / misses", `${s.cache.hits} / ${s.cache.misses}`],
    ["coalesced reads", s.cache.coalesced],
    ["304 Not Modified", s.cache.not_modified],
    ["evictions", s.cache.evictions],
    ["files in the site", s.site.files],
    ["reads from disk", s.site.reads],
    ["manifest re-reads", `${s.site.manifest_reloads} (${s.site.changes} changes)`],
    ["to-dos", `${s.db.todos} (${s.db.done} done)`],
    ["database writes", s.db.writes],
    ["list cache hits", s.db.list_cache_hits],
  ];
  stats.replaceChildren(...rows.flatMap(([k, v]) => {
    const dt = document.createElement("dt");
    const dd = document.createElement("dd");
    dt.textContent = k;
    dd.textContent = v;
    return [dt, dd];
  }));
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const text = title.value.trim();
  if (!text) return;
  title.value = "";
  await change("POST", "/api/todos", text);
  title.focus();
});

refresh();
