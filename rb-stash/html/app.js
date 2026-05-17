let state = {
  mode: "open", // "open" | "create"
  stashId: null
};

const backdrop = document.getElementById("backdrop");
const title = document.getElementById("title");
const subtitle = document.getElementById("subtitle");
const pass1 = document.getElementById("password");
const pass2 = document.getElementById("password2");
const confirmWrap = document.getElementById("confirmWrap");
const err = document.getElementById("error");

function showError(msg) {
  err.textContent = msg || "";
  err.classList.toggle("hidden", !msg);
}

function openUI(payload) {
  state.mode = payload.mode || "open";
  state.stashId = payload.stashId ?? null;

  title.textContent = state.mode === "create" ? "Skapa lösenord" : "Öppna stash";
  subtitle.textContent = state.mode === "create"
    ? "Välj ett lösenord för din container."
    : "Ange lösenordet för att öppna.";

  confirmWrap.classList.toggle("hidden", state.mode !== "create");

  pass1.value = "";
  pass2.value = "";
  showError("");

  backdrop.classList.remove("hidden");
  setTimeout(() => pass1.focus(), 0);
}

function closeUI() {
  backdrop.classList.add("hidden");
  pass1.value = "";
  pass2.value = "";
  showError("");
}

async function post(name, data) {
  const resource = (window.GetParentResourceName && GetParentResourceName()) || "m23-containerstash";
  await fetch(`https://${resource}/${name}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify(data || {})
  });
}

function validate() {
  const p1 = (pass1.value || "").trim();
  const p2 = (pass2.value || "").trim();

  if (!p1 || p1.length < 4) return "Lösenordet måste vara minst 4 tecken.";

  if (state.mode === "create") {
    if (!p2) return "Bekräfta lösenordet.";
    if (p1 !== p2) return "Lösenorden matchar inte.";
  }
  return null;
}

document.getElementById("cancel").addEventListener("click", async () => {
  await post("uiCancel", {});
  closeUI();
});

document.getElementById("submit").addEventListener("click", async () => {
  const v = validate();
  if (v) return showError(v);

  const p1 = (pass1.value || "").trim();

  await post("uiSubmit", {
    mode: state.mode,
    stashId: state.stashId,
    password: p1
  });

  closeUI();
});

window.addEventListener("message", (e) => {
  const data = e.data || {};
  if (data.action === "open") {
    const mode = data.mode || "open";
    const stashId = data.stashId ?? null;

    // Visa UI endast vid skapande av lösenord
    if (mode === "create") {
      return openUI({ mode, stashId });
    }

    // Aldrig visa UI vid öppning
    post("uiSubmit", { mode: "open", stashId, password: "" })
      .catch(() => {})
      .finally(() => {
        post("uiCancel", {}).catch(() => {});
        closeUI();
      });
    return;
  }
  if (data.action === "close") closeUI();
});

window.addEventListener("keydown", async (e) => {
  if (e.key === "Escape") {
    await post("uiCancel", {});
    closeUI();
  }
  if (e.key === "Enter" && !backdrop.classList.contains("hidden")) {
    document.getElementById("submit").click();
  }
});
