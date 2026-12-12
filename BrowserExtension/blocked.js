const api = globalThis.browser ?? globalThis.chrome;
const retry = document.querySelector("#retry");
const statusText = document.querySelector("#status-text");
let busy = false;

async function check(command = "status") {
  if (busy) return;
  busy = true;
  retry.disabled = true;
  try {
    const tab = await api.tabs.getCurrent();
    const status = await api.runtime.sendMessage({ command, tabID: tab?.id });
    const allowed = status?.allowed === true;
    const connectionFailed = location.hash === "#connection-error";
    document.body.classList.toggle("ready", allowed);
    statusText.textContent = allowed && connectionFailed ? "Your VPN is connected, but Claude could not connect. Check VPN settings, then retry." :
      allowed ? "Your VPN and protection are ready." :
      status?.reason === "setup" ? "Finish setting up Anti-Claude and its browser companion." :
      status?.reason === "unavailable" ? "Protection status is unavailable. Access stays paused." :
      "Waiting for a VPN connection.";
    if (connectionFailed) {
      document.querySelector(".lead").textContent = "Claude couldn’t use this connection.";
      document.querySelector("#explanation").textContent = "Make sure your VPN includes this browser. If it does, check your internet connection and try again.";
    }
    retry.replaceChildren(document.createTextNode(allowed ? "Continue to Claude ↗" : "Check again ↗"));
  } catch {
    statusText.textContent = "Open Anti-Claude to finish setup. Access stays paused.";
  } finally {
    retry.disabled = false;
    busy = false;
  }
}
retry.addEventListener("click", () => check("retry"));
check();
setInterval(() => check(), 2500);
