## Headless operation
This machine runs **headless** (often lid-closed, out of reach) as an always-on box for agent sessions.
The user works **remotely from a Mac** over SSH / Rex (`ssh://{{USER}}@{{HOSTNAME}}.local`).
Configured by dev-setup `roles/headless/setup.sh`; `roles/headless/README.md` lists every
change with its undo. Change headless config there too, not only on this machine.

- **Text mode** (`multi-user.target`): no GNOME session, no display, no keyring; `gsettings`
  changes do nothing until someone starts the desktop (`sudo systemctl start gdm`).
- **Keep it reachable.** Lid switch ignored, Wi-Fi powersave off (`zz-` NetworkManager drop-in),
  user services linger, SSH key-only. Don't change these, suspend the machine, or restart
  networking or sshd without asking: that can cut off the session the user is working through.
- **Say where commands run.** The user's Rex panes run on THIS machine; anything that must run on
  the Mac (e.g. an SSH tunnel) has to be labelled "on the Mac, in a local terminal".
- **Resources:** RAM is the bottleneck for many parallel sessions (headless browsers are the
  heaviest); push long builds to CI where possible.

## Browser logins (agent-driven)
The Playwright MCP runs `--headless --isolated` and loads `~/.browser-profiles/agent-state.json`
when it starts a browser. That file starts empty. When a task needs a site login, **you drive the
process**; the user only types credentials:

1. `agent-browser-login open <login URL>` starts the login browser if needed, opens the page, and
   prints a link for that tab. Run `agent-browser-login status` to list every tab with its link.
2. Tell the user in ONE short message, with nothing else to work out:
   - **On the Mac, in a local terminal** (not a Rex pane), unless it is already running:
     `ssh -N -L 9222:localhost:9222 {{USER}}@{{HOSTNAME}}.local`
   - **In the Mac's Chrome, open:** the exact link printed for that tab. It shows the live page,
     where they click and type. Name the page (title or URL). A browser can have several tabs, and
     each has its own link.
   - Then: "log in, and tell me when you're done".
   Don't send them to `chrome://inspect`: its "Open" box can't open tabs (it sends GET, and Chrome
   now requires PUT), and its list shows extra tabs that confuse things. Use it only if the link
   fails, and then name which entry to pick.
3. When they say they're done, check with `agent-browser-login status` (the tab should have moved
   past the login page).
4. **Ask before saving the login.** `agent-browser-export` (run it while the browser is still
   running; session-only cookies are lost when Chrome closes) writes the state file, and after
   that EVERY agent session's browser is logged in as that account. Suggest a separate,
   low-privilege account over the user's personal one.
5. `agent-browser-login stop`. Before your next Playwright call, close the Playwright browser if
   it is open (`browser_close`) so it reloads the state; if the login still doesn't show up, the
   Claude session needs a restart.
6. When the task no longer needs it, offer `agent-browser-login reset`, which deletes the profile
   and empties the state file.

Gotchas: Google often refuses sign-in in a remotely controlled browser. The fallback is headed
Chrome on Xvfb + x11vnc, not built yet. Only one browser can use the profile folder at a time.
Never print, copy or commit `agent-state.json` or the profile folder. If the Mac's Chrome is older
than this machine's (`google-chrome --version`), update the Mac or both together.

## GPU rendering (headless browsers, frame rates)
There is a GPU (Intel UHD 620, i915 + Mesa) and headless Chrome can use it, but **not by default**:
with no flags it renders WebGL on the CPU with SwiftShader (about 7-13 fps on a shader-heavy page,
and several cores busy). The agent Playwright MCP is launched with
`--config ~/.browser-profiles/playwright-mcp.json`, which passes
`--use-angle=vulkan --enable-features=Vulkan --ignore-gpu-blocklist --enable-gpu`, so its pages
render on the GPU (headless frames cap at about 60 fps).

- **Before trusting a frame rate, check the renderer.** In the page:
  `gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL)` must name
  `Intel(R) UHD Graphics 620`, not `SwiftShader`. A session started before 2026-12-12 still has the
  old MCP; restart it (or `browser_close`) to pick up the config.
- **Chrome you launch yourself** (Playwright scripts, `google-chrome --headless=new`) needs the
  same four flags (`launchOptions.args` in Playwright). `--use-gl=angle --use-angle=gl-egl` also
  works; `--use-angle=gl` does not (no display).
- **Access:** `ben` is in the `render` group, so `/dev/dri/renderD128` works without a console
  login. If the renderer says SwiftShader despite the flags, check `ls -l /dev/dri` and `id`.
- **Thermals:** GPU rendering is far cheaper than SwiftShader, but the GPU shares the CPU's
  package power; a long animated benchmark still heats the box. Close pages when done.
- The Playwright MCP refuses `file://` URLs; serve local test pages over `http://127.0.0.1`.
