# Beta validation checklist

## Known evidence

Earlier working Windows installation reported Blood 0.0.22, 15/15 tests, no Blood lint findings, engine compilation, SQLite snapshot, hide/show, and correct password finalization of an encrypted vault. The later WebView2 desktop host and simplified interface were reported working by the original developer. The source consolidation in this repository is new: a complete fresh installation on a separate Windows machine has not yet been verified.

Development environment checks included compiling the engine on Linux, real 7z create/verify/extract with synthetic files, rejection of a bad password, pending-vault finalization, byte-for-byte restore, SQLite catalog activity, C# source compilation against .NET Framework 4.8 and the pinned WebView2 SDK reference assemblies, and browser UI smoke tests with simulated native transport. None amounts to a security audit or a validated Windows binary release.

## Required before public binary distribution

- [ ] Fresh Windows 11 x64 test machine, ordinary user account; current OS and security definitions.
- [ ] Install from Setup.ps1 without AV exclusions. Review every dependency and downloaded artifact, verify hashes/signatures.
- [ ] Blood check, all tests passed and not refused, lint, build, native RPC and SQLite integrity.
- [ ] Start the desktop app, verify actual Local state, not browser preview.
- [ ] Create synthetic file and folder vaults, including spaces, apostrophes, Unicode, and notes.
- [ ] Verify with wrong password (failure), correct password (success); ensure interrupted operations are not reported successful.
- [ ] List contents; restore to a new directory; compare SHA256 of source and restored bytes. Check original remains unchanged.
- [ ] Confirm no overwrites, handling of duplicate destinations, wrong paths, missing provider, empty source, malformed or untrusted archives (isolated test only).
- [ ] Hide/show and catalogue removal do not delete original content.
- [ ] Close and relaunch; inspect catalog persistence and plaintext metadata.
- [ ] Audit password-handling, allowed process verbs, filesystem race/symlink/reparse behavior, untrusted archive extraction, UI messages, dependency vulnerabilities and Windows permissions.
- [ ] Review own-code and dependency licenses; publish a security contact, release notes, checksums and a tested distribution.

Use disposable files only. Do not report a test as passed merely because the script continued. Record exact exit codes and expected results. Do not disclose actual data or passwords in screenshots or logs.
