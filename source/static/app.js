const STATUS_LABELS = {
  todo: "To do",
  in_progress: "In progress",
  done: "Done"
};

const state = { tasks: [] };

const form = document.querySelector("#task-form");
const titleInput = document.querySelector("#task-title");
const submitButton = form.querySelector("button");
const message = document.querySelector("#board-message");
const columns = new Map(
  [...document.querySelectorAll(".column")].map((column) => [column.dataset.status, column])
);

function setMessage(text, tone = "error") {
  message.textContent = text;
  message.classList.toggle("is-ok", tone === "ok");
}

function formatDate(iso) {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return "just now";
  return new Intl.DateTimeFormat("en-GB", { day: "2-digit", month: "short" }).format(date);
}

async function api(path, options = {}) {
  const headers = { Accept: "application/json", ...(options.headers || {}) };
  if (options.body) headers["Content-Type"] = "application/json";

  const response = await fetch(path, {
    credentials: "same-origin",
    ...options,
    headers,
    signal: AbortSignal.timeout(10_000)
  });

  if (response.status === 204) return null;
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(payload.error || `Request failed with status ${response.status}`);
  }
  return payload;
}

function createCard(task) {
  const card = document.createElement("article");
  card.className = "card";
  card.dataset.status = task.status;

  const title = document.createElement("p");
  title.className = "card-title";
  title.textContent = task.title;

  const meta = document.createElement("p");
  meta.className = "card-meta";
  meta.textContent = `Added ${formatDate(task.createdAt)}`;

  const actions = document.createElement("div");
  actions.className = "card-actions";

  const select = document.createElement("select");
  select.className = "status-select";
  select.setAttribute("aria-label", `Status for ${task.title}`);
  for (const [value, label] of Object.entries(STATUS_LABELS)) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    option.selected = value === task.status;
    select.append(option);
  }
  select.addEventListener("change", () => updateStatus(task, select));

  const remove = document.createElement("button");
  remove.type = "button";
  remove.className = "icon-button";
  remove.setAttribute("aria-label", `Delete ${task.title}`);
  remove.textContent = "×";
  remove.addEventListener("click", () => deleteTask(task, card));

  actions.append(select, remove);
  card.append(title, meta, actions);
  return card;
}

function render() {
  for (const [status, column] of columns) {
    const cards = column.querySelector("[data-cards]");
    const counter = column.querySelector("[data-counter]");
    const empty = column.querySelector("[data-empty]");
    const tasks = state.tasks.filter((task) => task.status === status);

    cards.replaceChildren(...tasks.map(createCard));
    counter.textContent = String(tasks.length);
    empty.hidden = tasks.length > 0;
  }
}

async function loadTasks() {
  try {
    const payload = await api("/api/tasks");
    state.tasks = payload.tasks;
    render();
  } catch (error) {
    setMessage(`Could not load tasks. ${error.message}`);
  }
}

async function updateStatus(task, select) {
  select.disabled = true;
  try {
    const payload = await api(`/api/tasks/${task.id}`, {
      method: "PATCH",
      body: JSON.stringify({ status: select.value })
    });
    state.tasks = state.tasks.map((item) => (item.id === task.id ? payload.task : item));
    render();
    setMessage(`Moved “${task.title}” to ${STATUS_LABELS[payload.task.status]}.`, "ok");
  } catch (error) {
    select.value = task.status;
    select.disabled = false;
    setMessage(`Could not update the task. ${error.message}`);
  }
}

async function deleteTask(task, card) {
  if (!window.confirm(`Delete “${task.title}”?`)) return;
  card.style.opacity = "0.5";
  try {
    await api(`/api/tasks/${task.id}`, { method: "DELETE" });
    state.tasks = state.tasks.filter((item) => item.id !== task.id);
    render();
    setMessage(`Deleted “${task.title}”.`, "ok");
  } catch (error) {
    card.style.opacity = "";
    setMessage(`Could not delete the task. ${error.message}`);
  }
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const title = titleInput.value.trim();
  if (!title) return;

  submitButton.disabled = true;
  submitButton.textContent = "Adding…";
  try {
    const payload = await api("/api/tasks", { method: "POST", body: JSON.stringify({ title }) });
    state.tasks = [payload.task, ...state.tasks];
    titleInput.value = "";
    render();
    setMessage(`Added “${payload.task.title}”.`, "ok");
  } catch (error) {
    setMessage(`Could not add the task. ${error.message}`);
  } finally {
    submitButton.disabled = false;
    submitButton.textContent = "Add task";
  }
});

function formatUptime(seconds) {
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  if (hours > 0) return `${hours}h ${minutes}m`;
  return `${minutes}m`;
}

async function loadRuntime() {
  const instanceText = document.querySelector("#stat-instance");
  const azText = document.querySelector("#stat-az");
  const dbText = document.querySelector("#stat-db");
  const dbMeta = document.querySelector("#stat-db-meta");

  try {
    const [health, info] = await Promise.all([api("/api/health"), api("/api/info")]);
    const instance = info.instance;

    instanceText.textContent = instance.id;
    instanceText.title = instance.id;
    azText.textContent = instance.az;

    const online = health.database === "ok";
    dbText.textContent = online ? "Connected" : "Unavailable";
    dbText.style.color = online ? "var(--done)" : "var(--accent-dark)";
    dbMeta.textContent = online
      ? `SELECT 1 · ${health.databaseLatencyMs} ms`
      : String(health.database).replaceAll("_", " ");

    document.querySelector("#info-instance").textContent = instance.id;
    document.querySelector("#info-az").textContent = instance.az;
    document.querySelector("#info-type").textContent = instance.type;
    document.querySelector("#info-region").textContent = instance.region;
    document.querySelector("#info-version").textContent = info.version;
    document.querySelector("#info-uptime").textContent = formatUptime(info.uptimeSeconds);
  } catch (error) {
    dbText.textContent = "Unavailable";
    dbText.style.color = "var(--accent-dark)";
    dbMeta.textContent = "api unreachable";
    setMessage(`Could not read runtime health. ${error.message}`);
  }
}

render();
loadTasks();
loadRuntime();
setInterval(loadRuntime, 60_000);
