// Capoo Pet — Local-Only Browser URL Bridge (127.0.0.1:47321)
// Sends only active tab metadata locally; strips URL/title in private/incognito tabs.

const ENDPOINT = "http://127.0.0.1:47321/tab";
const api = typeof browser !== "undefined" ? browser : chrome;

let lastSig = "";

function extractDomain(rawUrl) {
  try {
    return new URL(rawUrl).hostname.toLowerCase().replace(/^www\./, "");
  } catch (_) {
    return "";
  }
}

async function sendTab(tab) {
  if (!tab) return;
  const isPrivate = Boolean(tab.incognito);
  const payload = isPrivate
    ? { incognito: true, domain: "", url: "", title: "" }
    : {
        incognito: false,
        domain: extractDomain(tab.url || ""),
        url: (tab.url || "").slice(0, 300),
        title: (tab.title || "").slice(0, 140),
      };

  const sig = `${payload.incognito}|${payload.domain}|${payload.title}`;
  if (sig === lastSig) return;
  lastSig = sig;

  try {
    await fetch(ENDPOINT, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });
  } catch (_) {
    // Capoo Pet daemon not running; ignore silently
  }
}

async function syncActiveTab() {
  try {
    const tabs = await api.tabs.query({ active: true, lastFocusedWindow: true });
    if (tabs && tabs[0]) await sendTab(tabs[0]);
  } catch (_) {}
}

api.tabs.onActivated.addListener(() => syncActiveTab());
api.tabs.onUpdated.addListener((_tabId, changeInfo, tab) => {
  if (tab && tab.active && (changeInfo.url || changeInfo.title || changeInfo.status === "complete")) {
    sendTab(tab);
  }
});
api.windows.onFocusChanged.addListener((winId) => {
  if (winId !== api.windows.WINDOW_ID_NONE) syncActiveTab();
});

syncActiveTab();
