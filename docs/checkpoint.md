# Faber: project checkpoint

Date: 2026-12-04

This document captures the agreed architecture and implementation progress from the Faber interactive building session. It is a handoff, not a replacement for the source repository. The source code in the user's local repository is authoritative; this checkpoint records the intended contracts and the code discussed in chat. No new provisioning rules are finalized by this document.

## 1. Project objective

Faber is a personal, repeatable workstation provisioning system named after the Forerunner Master Builder from Halo. It should configure a fresh machine through an interactive terminal interface, with declarative software manifests, reusable Bash lifecycle handlers, machine profiles and centrally maintained dotfiles.

The user implements and tests the code locally, with ChatGPT proposing incremental changes. Discuss important architectural decisions before implementing them. Prefer small, testable steps over introducing abstractions without a current use case. The user prefers concise, direct explanations and no unnecessary diagrams or bullet lists in conversation.

## 2. Settled decisions

| Concern | Decision |
|---|---|
| Project name | `faber` (not Mantle) |
| Platforms | Pop!_OS, Ubuntu, macOS |
| Architectures | amd64 and arm64 where supported |
| Implementation | Bash; bootstrap compatible with macOS Bash 3.2, main application targets Bash 5+ |
| Package managers | APT on Linux, Homebrew on macOS |
| Interactive UI | Gum, with profile selection, module multi-selection, component submenus and final plan confirmation |
| Scope | Full workstation: essentials, development, applications, infrastructure, gaming and security |
| Manifest format | JSON, parsed by jq; one manifest per module |
| Profiles | JSON lists of component IDs; Minimal, Development, Gaming, Full, and Custom are planned |
| Dotfile management | Chezmoi; Bash handles provisioning, Chezmoi handles dotfiles |
| Chezmoi installation | On demand as a component dependency, not during bootstrap |
| Version policy | Mixed: pin language runtimes, stable applications; exact pinning implementation deferred |
| Lifecycle | Separate check, install, configure, verify functions at handler/type level |
| Failure handling | Fail fast |
| Dependencies | Automatically include dependencies in final plan; user approves the complete plan |
| State | Inspect actual system every run; no persisted installed-component ledger |
| Config conflicts | Prompt; never silently overwrite existing user configuration |
| Privileges | Never run Faber as root; individual operations use sudo when needed |
| Security | Trusted package sources; no secrets in Git; avoid arbitrary shell execution from manifests |

Faber should be idempotent in the sense that it skips already-installed software and reconciles configuration on subsequent runs. This is not yet full reproducibility: version pinning, cross-platform tests and configuration management are still pending.

## 3. Development stack decisions

| Tool or language | Selected approach |
|---|---|
| Interactive shell | Zsh, without Oh My Zsh or a plugin manager initially |
| Terminal | Ghostty |
| Prompt | Native custom Zsh prompt initially; Starship optional/deferred, user is not sold on it |
| History fuzzy search | fzf, typically Ctrl+R |
| Inline history suggestions | zsh-autosuggestions |
| History substring navigation | zsh-history-substring-search, using arrow keys |
| Syntax highlighting | zsh-syntax-highlighting |
| Completion | Native compinit |
| Directory navigation | zoxide |
| Modern ls | eza, maintained successor to exa |
| Modern cat | bat; account for batcat naming on Linux |
| File finding | fd; account for fdfind naming on Linux |
| Text searching | ripgrep |
| System monitor | btop |
| Other candidates | delta, lazygit, dust, tldr; not all added to manifests yet |
| History sync | Atuin discussed, not selected; local history preferred initially |
| Python | uv |
| Node.js | nodenv and node-build |
| Rust | rustup and Cargo |
| Go | goenv; automatic GOTOOLCHAIN download policy not decided |
| Java | SDKMAN!; Maven/Gradle as appropriate |
| C/C++ | GCC/Clang, CMake, Ninja, Make, debuggers and clang tooling; Apple Command Line Tools and Homebrew LLVM on macOS |
| Lua | Native package manager; LuaRocks if needed |
| Runtime managers | Separate language-specific tools rather than mise |
| Neovim | First-class component, custom Lua config using Kickstart.nvim as a reference, not adopting a full distribution |

Neovim plugin candidates (not yet installed or finalized individually): lazy.nvim, fzf-lua, oil.nvim, blink.cmp, native LSP + nvim-lspconfig, Mason, nvim-treesitter, conform.nvim, nvim-dap, gitsigns.nvim, lualine.nvim, which-key.nvim. Commit a plugin lockfile if using lazy.nvim. Build configuration incrementally.

Additional workstation modules planned: Git/GitHub CLI, Docker Engine/Compose, kubectl, Helm, Terraform, Ansible, JetBrains Toolbox, VS Code, OpenCode, Codex, desktop applications, gaming and security. Tailscale and fresh SSH keys can be handled later; the user chose development environment first.

## 4. Current repository and structure

Local repository: `~/projects/faber`, Git branch initially `main`.

Current/introduced files (actual local contents should be inspected when resuming):

```text
faber/
├── bootstrap.sh
├── faber.sh
├── lib/
│   ├── platform.sh
│   ├── packages.sh
│   ├── logging.sh
│   ├── manifest.sh
│   ├── resolver.sh
│   ├── lifecycle.sh
│   ├── profiles.sh
│   └── interactive.sh
├── handlers/
│   └── package.sh
├── modules/
│   └── essentials.json
├── profiles/
│   ├── development.json
│   └── custom.json
├── dotfiles/
└── README.md
```

Future module manifests include core, shell, terminal, editors/neovim, git, languages, containers, infrastructure, applications, security and gaming. Exact filenames and IDs can be decided as those modules are introduced. `versions.json` is proposed, not implemented.

## 5. Architecture and interfaces

### Bootstrap (`bootstrap.sh`)

Bootstrap detects platform, installs prerequisites, verifies modern Bash and hands control to `faber.sh` with `exec`. It does not provision dotfiles, the development stack or security settings. It rejects root execution.

Linux prerequisites: Bash, curl, ca-certificates, Git, jq, Gum. APT first; Gum fallback is an official versioned `.deb` with a pinned SHA256 checksum. Gum 0.17.0-1 installed successfully on Pop!_OS. Gum reports `version unknown (built from source)`, but dpkg identifies the installed package version. macOS uses Homebrew for Bash, Gum, Git and jq; Homebrew must already exist, and bootstrap locates it in PATH or standard Intel/ARM paths. No automatic remote Homebrew installer. Chezmoi was removed from bootstrap.

The bootstrap and shared logging/platform libraries are meant to be Bash 3.2 compatible. Main Faber uses Bash 5+. Bootstrap has been exercised on Pop!_OS only. Bootstrap may upgrade its specific prerequisites, unlike ordinary package installation which skips installed packages.

### Platform (`lib/platform.sh`)

`detect_platform` sets `OS` (`linux` or `darwin`), `DISTRO` (`pop`, `ubuntu`, `macos`), `VERSION`, `ARCH` (`amd64`, `arm64`) and `PACKAGE_MANAGER` (`apt`, `brew`). Unsupported platforms return nonzero. Depends on logging after the refactor.

### Logging (`lib/logging.sh`)

`log_info`, `log_success`, `log_warn`, `log_error`, `fail`. All log output goes to stderr, leaving stdout available for JSON and selections. Functions accept a message, not a printf format string. `fail` logs and exits 1; libraries generally return failures instead of calling it.

### Package operations (`lib/packages.sh`)

`package_installed NAME` returns 0 installed, 1 missing/not fully installed, 2 inspection failure where detectable. APT uses dpkg-query and Homebrew uses installed formula listings. `install_packages NAME...` batches missing packages, skips installed packages and propagates inspection errors. `install_casks NAME...` is macOS only. `update_packages` refreshes APT/Homebrew metadata. No `-y` for APT; users can inspect package changes. Repository refresh should ultimately happen centrally, not per component.

### Manifests (`lib/manifest.sh`)

`load_manifests DIRECTORY` slurps module JSON files into an array on stdout, with nullglob confined to a subshell. `validate_manifests` consumes the array on stdin and checks module/component structure, duplicate IDs, `type: package`, nonempty package mappings for APT/Brew, and dependency arrays. `list_modules`, `list_components`, `get_component ID` also consume registry JSON on stdin and output JSON. A missing component returns nonzero.

Current schema example:

```json
{
  "id": "essentials",
  "name": "Essential Utilities",
  "description": "Foundational workstation utilities",
  "components": [
    {
      "id": "essentials.fd",
      "name": "fd",
      "description": "Fast file and directory search",
      "type": "package",
      "packages": {"apt": ["fd-find"], "brew": ["fd"]},
      "dependencies": []
    }
  ]
}
```

Component IDs are intended to be globally unique and namespaced by module. Only package components are supported at present. Do not add arbitrary commands to JSON. More complex software will use registered dedicated handlers, when needed.

### Resolver (`lib/resolver.sh`)

`component_supported` and `get_component_packages` consume one component as JSON via stdin; platform compatibility currently means that the package mapping includes `$PACKAGE_MANAGER`. This does not prove package availability for the OS release.

`resolve_dependencies ID...` consumes the manifest registry via stdin and returns an ordered JSON array of component IDs. It uses jq `INDEX` and recursive depth-first traversal, maintaining `.done`, `.order` and the current path. It deduplicates, orders dependencies before dependents, rejects unknown components, cycles and unsupported components in the reachable graph. No system modification or persistent state.

`resolve_profile_selection MANIFESTS_JSON` consumes a profile through stdin and emits `{ "selected": [...], "unavailable": [...] }`, filtering unsupported profile defaults for the current package manager. Unsupported dependencies of selected components still fail during dependency resolution.

### Profiles (`lib/profiles.sh`)

`load_profiles DIRECTORY`, `validate_profiles MANIFESTS_JSON` (profiles via stdin), `list_profiles`, `get_profile ID`, `get_profile_components`. Profiles contain id, name, optional description and a unique array of known component IDs. Custom is an empty profile; profile choices can be modified interactively without editing the manifest. Only Development and Custom have been introduced; expand the remaining profiles when useful.

### Lifecycle (`lib/lifecycle.sh`)

`execute_component COMPONENT_JSON` dispatches by a fixed `case` statement, not arbitrary manifest functions. It calls check, skips install if already installed, then calls configure and verify regardless. Unexpected failures terminate the plan. `execute_plan MANIFESTS_JSON PLAN_JSON` traverses ordered component IDs. The original `while read` implementation was changed to `mapfile` plus a `for` loop to preserve terminal stdin for APT and future prompts.

Handler check contract: 0 installed; 1 missing or partial; 2 inspection failure. Install/configure/verify succeed with 0 or fail with nonzero. Explicitly propagate errors, because Bash `set -e` is suppressed in some conditional contexts.

### Package handler (`handlers/package.sh`)

`package_names COMPONENT_JSON` resolves package names via `get_component_packages`, validates package-name syntax and emits one name per line. `package_check COMPONENT_JSON` checks each package and aggregates missing vs inspection failure. `package_install COMPONENT_JSON` maps package names into an array and calls `install_packages`. `package_configure COMPONENT_JSON` is a no-op when no configuration field exists; it deliberately rejects declared configuration because Chezmoi integration is not yet implemented. `package_verify COMPONENT_JSON` checks package status again; does not verify command or application functionality yet.

Cask installation is available at the lower library level but is not yet exposed by the manifest package handler. Flatpak, official release downloads, runtime-specific handlers and service configuration are not implemented yet.

### Interactive (`lib/interactive.sh`) and orchestrator (`faber.sh`)

`choose_items HEADER ITEMS_JSON DEFAULT_IDS_JSON MODE` is the Gum wrapper. It returns JSON arrays of selected IDs and displays names plus IDs using tab-separated labels. `choose_profile PROFILES_JSON` returns one profile ID. `choose_components MANIFESTS_JSON DEFAULT_IDS_JSON` filters platform-compatible components, allows module multi-selection, then per-module component selection. `show_plan MANIFESTS_JSON PLAN_JSON SELECTED_JSON` displays ordered components, resolved packages and whether each is selected or a dependency.

`faber.sh` sources libraries and the package handler, detects platform, loads and validates manifests/profiles, displays banner, chooses profile and components, resolves dependencies, shows plan, requests final confirmation (default No), then calls `execute_plan`. No selected components exits without provisioning. No extra infrastructure needed for this architecture.

## 6. Verification status

| Area | Actual observed status |
|---|---|
| Bootstrap | Passed on Pop!_OS, including Gum install and repeat execution |
| Platform | `pop 26.04`, `amd64`, APT detected correctly |
| Package abstraction | Existing-package path passed |
| Logging | Incorrect printf-style calls corrected; retest passed |
| Manifest loading/validation | Passed initial essentials registry |
| Component lookup/platform resolution | `essentials.fd` returned `fd-find` on Pop!_OS |
| Dependency resolver | Duplicate selection and transitive ordering tests passed locally |
| Lifecycle | Existing-package execution plan passed |
| Profiles | Development resolution passed |
| Interactive UI | User confirmed deselection, cancellation and profile navigation work; empty selection exits and existing-package plan succeeds |
| Missing-package execution | Not yet confirmed |
| Ubuntu and macOS | Not yet tested |
| Chezmoi | Not implemented |
| Actual Zsh/Ghostty/Neovim setup | Not implemented |

Last observed successful Faber run displayed the Development plan for ripgrep, fd and Build Tools and completed all three without installation. A separate run printed `No components selected`. The user reports testing cancellation and profiles successfully.

## 7. Immediate next action

The previous response provided an expanded `modules/essentials.json` and updated `profiles/development.json`. The user agreed to proceed but has not yet confirmed that they edited the manifests or executed the expanded plan. Do not assume it is already installed.

Add these five independent package components, preserving the existing three. All have `type: "package"` and `dependencies: []`.

| ID | APT | Brew |
|---|---|---|
| `essentials.eza` | eza | eza |
| `essentials.bat` | bat | bat |
| `essentials.fzf` | fzf | fzf |
| `essentials.zoxide` | zoxide | zoxide |
| `essentials.btop` | btop | btop |

Existing components: `essentials.ripgrep` (ripgrep/ripgrep), `essentials.fd` (fd-find/fd), `essentials.build-tools` (build-essential + pkg-config on APT, pkg-config on Brew; macOS compiler setup still separate).

Development profile should list all eight component IDs. Custom remains empty. Run `./faber.sh`, select Development, approve plan and verify the missing-package path. No Bash changes should be needed for this test. The package name batcat/fdfind and older distro eza availability should be accounted for in the shell stage.

After this test, the next implementation phase is Chezmoi integration, then Zsh and Ghostty. Starship remains optional. Chezmoi should be an on-demand component such as `core.chezmoi`; first verify package availability and decide a trusted fallback where needed. Design configuration targets, conflict prompting, and scoped application before enabling actual dotfile deployment. Do not let a single component unexpectedly apply the whole repository. Then build the custom Zsh configuration with fzf, autosuggestions, substring history, syntax highlighting, zoxide and eza/bat aliases. Build Neovim after the shell foundation; it is especially important to the user.

## 8. Known gaps and follow-up checks

These are unresolved limitations or review items, not new finalized requirements.

| Topic | Limitation |
|---|---|
| Gum preselection | User verified interactive selection/cancellation, but the previously proposed wrapper passes preselection through stdin while choices are supplied as positional args. Explicitly verify that Development is actually preselected; if necessary use Gum's documented selected-option flags and correct ID/label handling. |
| JSON empty selections | Check all empty-array paths; avoid interpreting a blank here-string as a single empty ID. |
| Platform compatibility | APT/Brew mapping alone doesn't account for release availability, architecture or macOS version. |
| Manifest validation | Not yet strict about namespace, package-specific configuration fields or all unselected dependency graphs. |
| Plan preview | Shows selected vs dependency and package names; no installed-status or repository availability yet. |
| Error handling | Package manager failure detection is best effort; review cask lookup, subprocess failures and fail-fast behaviour under Bash conditional execution. |
| APT refresh | Bootstrap updates metadata; direct `./faber.sh` currently does not guarantee a refresh. Centralized refresh/preflight is pending. |
| Configuration | Chezmoi absent; no dotfile conflict UI, no scoped apply, no configuration verification. |
| macOS support | Homebrew cask dispatch and compiler toolchain setup are pending; bootstrap and lifecycle not tested on macOS. |
| Versions | Mixed policy chosen, not enforced yet; `versions.json` is a proposal. |
| Tests | No automated test suite yet. Current tests are manual shell invocations. |
| Bootstrap trust | Pinned release hashes were previously provided; review authoritative release metadata when changing them. Existing dependency versions are not universally enforced. |

## 9. Workstation background (only relevant context)

The user rebuilt their gaming/development PC after a Windows malware incident in November 2026. Both internal SSDs were discarded and a fresh encrypted Pop!_OS 26.04 installation was made. The old Windows files are backups, not a trusted source of executables, browser profiles, dotfiles or keys. Keep secrets out of Faber and reinstall tools from trusted sources.

Desktop: Ryzen 9 5950X, RTX 3080 Ti, 64 GB RAM, two Samsung 980 PRO 1 TB SSDs (verified during rebuild; earlier descriptions called them 990 PRO). Primary drive contains encrypted EXT4 Pop!_OS, secondary EXT4 mounted at `/mnt/storage` with Steam library `/mnt/storage/games`. UFW enabled, AppArmor active, automatic updates enabled during setup. Gaming operational using Proton; system76-power Performance profile works. NVIDIA 595.104.02 was retained after DOOM ran; do not change graphics stack as part of development setup without reason. GameMode has a nonfatal I/O priority test mismatch. Bitwarden and Zen installed, Steam configured. The MacBook is a 2019 Intel i7 model. Cross-platform provisioning is therefore immediately useful.

The user has a homelab (ark, mendicant, offensive, reclaimer), with compromised Windows SSH keys replaced by a separate MacBook key. New Linux workstation keys and Tailscale access deferred until after the development environment. Infrastructure audit found no unauthorized SSH access in available logs. No need to revisit the malware investigation for Faber.

## 10. Resume prompt

Attach this document in a new chat and, ideally, provide the current Faber source tree or repository link. Say:

> Continue the interactive Faber implementation from this checkpoint. Treat the current repository as authoritative. We are at the expanded essentials manifest test, followed by Chezmoi and Zsh. Preserve the agreed architecture and decisions, including deferring Starship. I will implement and test each change locally. Do not redesign the project or jump ahead into unrelated modules. Verify any new third-party install commands against official sources and call out limitations.

