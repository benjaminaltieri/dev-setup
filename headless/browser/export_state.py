# Save cookies + localStorage from the agent profile to a Playwright storage-state file.
import os, sys, pathlib
from playwright.sync_api import sync_playwright
home = pathlib.Path.home()
profile = home / ".browser-profiles/agent"
out = home / ".browser-profiles/agent-state.json"
port = os.environ.get("PORT", "9222")
with sync_playwright() as p:
    try:  # login browser still running: read from it
        b = p.chromium.connect_over_cdp(f"http://127.0.0.1:{port}")
        ctx = b.contexts[0]; src = "running login browser"
    except Exception:
        b = None
        ctx = p.chromium.launch_persistent_context(str(profile), channel="chrome", headless=True,
                                                   args=["--password-store=basic"])
        src = "profile on disk"
    tmp = out.with_suffix(".tmp")
    os.umask(0o077)
    ctx.storage_state(path=str(tmp))
    os.replace(tmp, out); os.chmod(out, 0o600)
    import json; d = json.loads(out.read_text())
    domains = sorted({c["domain"].lstrip(".") for c in d["cookies"]})
    print(f"Saved from {src}: {len(d['cookies'])} cookies, {len(d['origins'])} origins -> {out}")
    print("Domains:", ", ".join(domains) or "(none)")
    (b.close() if b else ctx.close())
