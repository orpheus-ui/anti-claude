/* The macOS filter enforces security. These rules provide browser navigation UX. */
const api = globalThis.browser ?? globalThis.chrome;
const domains = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com"];
const warningURL = api.runtime.getURL("blocked.html");
const ruleID = tabID => 10_000 + tabID;
let checking;

function isClaudeURL(value) {
  try {
    const url = new URL(value);
    return ["http:", "https:"].includes(url.protocol) &&
      domains.some(domain => url.hostname === domain || url.hostname.endsWith("." + domain));
  } catch { return false; }
}

async function readStatus() {
  // Coalesce overlapping page/alarm checks; never cache an allow decision.
  if (!checking) checking = api.runtime.sendNativeMessage("io.github.anticlaude", { command: "status" })
    .then(status => ({ allowed: status?.protocolVersion === 1 && status.allowed === true, reason: status?.reason ?? "unavailable" }))
    .catch(() => ({ allowed: false, reason: "setup" }))
    .finally(() => { checking = undefined; });
  return checking;
}

async function removeAllows() {
  const rules = await api.declarativeNetRequest.getSessionRules();
  await api.declarativeNetRequest.updateSessionRules({ removeRuleIds: rules.map(rule => rule.id) });
}

async function refresh() {
  const status = await readStatus();
  if (!status.allowed) {
    await removeAllows();
    const tabs = await api.tabs.query({});
    for (const tab of tabs) {
      if (isClaudeURL(tab.url)) {
        await api.storage.session.set({ [String(tab.id)]: tab.url });
        await api.tabs.update(tab.id, { url: warningURL });
      }
    }
  }
  return status;
}

api.runtime.onInstalled.addListener(() => { removeAllows().catch(() => {}); });
api.action.onClicked.addListener(() => { api.tabs.create({ url: warningURL }).catch(() => {}); });
api.runtime.onStartup.addListener(() => { removeAllows().then(refresh).catch(() => {}); });
api.alarms.create("check-protection", { periodInMinutes: 0.5 });
api.alarms.onAlarm.addListener(() => { refresh().catch(() => {}); });
api.tabs.onRemoved.addListener(tabID => {
  api.storage.session.remove(String(tabID)).catch(() => {});
  api.declarativeNetRequest.updateSessionRules({ removeRuleIds: [ruleID(tabID)] }).catch(() => {});
});
api.webNavigation.onBeforeNavigate.addListener(details => {
  if (details.frameId !== 0 || !isClaudeURL(details.url)) return;
  api.storage.session.set({ [String(details.tabId)]: details.url }).catch(() => {});
  refresh().catch(() => {});
});
api.webNavigation.onErrorOccurred.addListener(details => {
  if (details.frameId !== 0 || !isClaudeURL(details.url)) return;
  if (["net::ERR_ABORTED", "NS_BINDING_ABORTED"].includes(details.error)) return;
  // Readiness is not proof that this destination was routed through the tunnel.
  // A split-tunnel exclusion can fail even while both providers are healthy.
  (async () => {
    await api.storage.session.set({ [String(details.tabId)]: details.url });
    await api.declarativeNetRequest.updateSessionRules({ removeRuleIds: [ruleID(details.tabId)] });
    await api.tabs.update(details.tabId, { url: warningURL + "#connection-error" });
  })().catch(() => {});
});

api.runtime.onMessage.addListener((message, sender, respond) => {
  // Only our own warning page can request a retry. No webpage/content-script bridge.
  if (!sender.url?.startsWith(warningURL) || sender.id !== api.runtime.id) return false;
  (async () => {
    const status = await readStatus();
    const proposedTab = sender.tab?.id ?? message.tabID;
    const currentTab = Number.isInteger(proposedTab) ? await api.tabs.get(proposedTab) : undefined;
    const tabID = currentTab?.url?.startsWith(warningURL) ? proposedTab : undefined;
    const stored = tabID === undefined ? {} : await api.storage.session.get(String(tabID));
    const destination = stored[String(tabID)] ?? "https://claude.ai/";
    if (message.command === "retry" && status.allowed && tabID !== undefined && isClaudeURL(destination)) {
      await api.declarativeNetRequest.updateSessionRules({
        removeRuleIds: [ruleID(tabID)],
        addRules: [{ id: ruleID(tabID), priority: 2, action: { type: "allow" },
          condition: { tabIds: [tabID], requestDomains: domains, resourceTypes: ["main_frame"] } }]
      });
      await api.tabs.update(tabID, { url: destination });
    }
    return { ...status, destination: isClaudeURL(destination) ? destination : "https://claude.ai/" };
  })().then(respond, () => respond({ allowed: false, reason: "unavailable" }));
  return true;
});
