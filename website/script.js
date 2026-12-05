(function () {
  const healthStatusEl = document.getElementById("health-status");
  const healthDetailEl = document.getElementById("health-detail");
  const latencyValueEl = document.getElementById("latency-value");
  const serverHeaderEl = document.getElementById("server-header");
  const serverHeaderDetailEl = document.getElementById("server-header-detail");
  const lastCheckedEl = document.getElementById("last-checked");
  const originUrlEl = document.getElementById("origin-url");
  const recheckBtn = document.getElementById("recheck-btn");

  async function runLiveChecks() {
    recheckBtn.disabled = true;
    healthStatusEl.textContent = "Checking...";
    healthStatusEl.className = "metric-value status-pending";
    originUrlEl.textContent = `Origin: ${window.location.origin}`;

    const startedAt = performance.now();

    try {
      const healthResponse = await fetch("/health", { cache: "no-store" });
      const elapsedMs = Math.round(performance.now() - startedAt);
      const bodyText = (await healthResponse.text()).trim();
      const serverHeader = healthResponse.headers.get("server") || "Not exposed";

      latencyValueEl.textContent = `${elapsedMs} ms`;

      if (healthResponse.ok && bodyText === "OK") {
        healthStatusEl.textContent = `HTTP ${healthResponse.status} (${bodyText})`;
        healthStatusEl.className = "metric-value status-ok";
        healthDetailEl.textContent = "Endpoint returned plain text OK";
      } else {
        healthStatusEl.textContent = `HTTP ${healthResponse.status}`;
        healthStatusEl.className = "metric-value status-error";
        healthDetailEl.textContent = `Unexpected response body: "${bodyText}"`;
      }

      serverHeaderEl.textContent = serverHeader;
      const versionHidden = serverHeader.toLowerCase() === "nginx";
      serverHeaderDetailEl.textContent = versionHidden
        ? "Version hidden (server_tokens off active)"
        : "Header reported by web server";
    } catch (error) {
      healthStatusEl.textContent = "Unreachable";
      healthStatusEl.className = "metric-value status-error";
      healthDetailEl.textContent = error.message || "Failed to reach /health";
      latencyValueEl.textContent = "--";
      serverHeaderEl.textContent = "--";
      serverHeaderDetailEl.textContent = "Serve via Nginx (not file://) for live checks";
    } finally {
      lastCheckedEl.textContent = new Date().toLocaleTimeString();
      recheckBtn.disabled = false;
    }
  }

  recheckBtn.addEventListener("click", runLiveChecks);
  document.addEventListener("DOMContentLoaded", runLiveChecks);
})();
