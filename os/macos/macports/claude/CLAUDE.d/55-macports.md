### MacPorts Mac (Intel)
- No Homebrew on this machine; never install it or suggest `brew`. Packages come from MacPorts
  (`/opt/local`, list in `os/macos/macports/macports.txt`), installed binary-only:
  `sudo port -N -b install <port>`. Warn before anything that would compile from source.
- Other CLIs are official release binaries in `~/.local/bin` (`gh`, `op`); Rust tools come prebuilt
  through `cargo binstall --disable-strategies compile`.
- Ask before installing new tools or packages unless they are clearly needed.
- `sudo` has no TTY from an agent's shell: use `sudo -A` with a `SUDO_ASKPASS` dialog script so Ben
  types the password in a macOS dialog.
