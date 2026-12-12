# Ask the login browser to shut down cleanly (flushes cookies to the profile on disk).
import os
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b = p.chromium.connect_over_cdp(f"http://127.0.0.1:{os.environ.get('PORT','9222')}")
    b.new_browser_cdp_session().send("Browser.close")
