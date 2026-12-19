# Changelog

All notable changes to this project are documented here.

## [Unreleased]

## [0.4.0] - 2026-12-19

### Added

- Detect package-manager ownership and available versions across built-in adapters, with safe manager-specific update guidance and documented Bun/Deno manual-install commands.

## [0.3.2] - 2026-11-13

### Fixed

- Installers now discover and confirm shell startup files before adding hooks or completions, accept an explicit `--rc-file`, and report setup paths and outcomes. The source installer also configures the documented PowerShell update hook in the confirmed `$PROFILE`.

## [0.3.1] - 2026-11-13

### Fixed

- Structured and colorized doctor output for terminals, kept redirected output plain, preserved readable adapter text during environment-value redaction, and treated missing refresh history as not checked.

## [0.3.0] - 2026-11-13

### Added

- Added a plain-text command help guide with per-command usage, options, and examples.
- Added local `doctor` findings for settings, adapter health, current probes, cache records, refresh history, and cache access.
- Recorded bounded refresh timestamps and outcome categories while preserving last-known-good target data after failures.

### Changed

- Upgraded the adapter protocol to v2, requiring `health` support from every adapter; existing custom v1 adapters must be updated. The software remains unofficial.

### Fixed

- Bounded cache record reads, rejected non-regular cache records, capped health checks, guarded duration overflow, redacted matching environment values from adapter health text, and completed Bash/Zsh capability suggestions.
- Dispatch Cloudflare Pages deployment from the validated release workflow.
- Made release workflow dispatch the Pages deployment without requiring a checked-out repository.

## [0.2.0] - 2026-11-12

### Added

- Standalone Linux amd64 and arm64 release bundles with SHA-256 checksums, a checksum-verifying Pages installer, and a version command.
- Proven update guidance for native and npm-managed Claude Code installations and standalone, npm, and Homebrew Codex CLI installations.

### Fixed

- Preserved shell pipeline operators in displayed update commands so commands such as the Codex installer remain copy-pasteable.
- Added horizontal separators between each utility group in the update table.

## [0.1.0] - 2026-10-27

### Added

- The update table now shows the installed `Current` version separately from each semantic `Target`.
- Built-in checkers now resolve current releases from official Node.js, Bun, Deno, fnm, and Codex release sources.
- Added a conservative built-in Claude Code checker using `claude --version` and the official release feed.
- Node detection now uses proven fnm or nvm installation ownership when available.
- Deterministic offline fixtures cover release lookup, manager selection, protocol whitespace, and offline failures.
- Optional multi-target update choices and a readable terminal update table.
- Aligned ASCII table rendering with a spanning section header for terminal output.
- Centered grouped tool/source labels and removed repeated labels across version rows.
- Added odd-height grouped version rows so shared labels are vertically centered.

### Fixed

- Shell-triggered background refreshes now separate local current probes from cached remote target discovery.
- Bounded plugin stdout/stderr capture and serialized dismissal writes with refresh state.
- Rejected remote target fields from `current` responses so local probing cannot smuggle refresh behavior into shell startup.
- Prevented failed local probes from rendering cached targets without a confirmed current version.
- Bounded background refresh lifetime, reduced duplicate refresh work, sanitized terminal controls, and corrected prerelease ordering.
- Cleaned up descendant processes from timed-out or completed plugin requests on Unix.
- Prevented false `up_to_date` results when release lookup fails.
- Hardened cache identity, RFC3339 validation, duplicate plugin-ID precedence, and stale refresh-lock recovery.
- Preserved the last valid cache when a refresh returns `unknown`.
