# Security policy

## Supported status

Pandora's Box is currently in experimental beta. Independent security testing has not yet been completed.

## Intended use

Pandora's Box protects user-owned or authorized files through encrypted local archives. Encryption requires an explicit user action and preserves original files. The application does not perform automatic background encryption, secure deletion, or access control over plaintext folders. Unauthorized use is prohibited.

## What is protected

The 7z provider creates password-protected archives using AES-256 and encrypted headers. The engine requires a successful content verification and a noninteractive header/empty-password check before finalizing a vault. This is a local preflight, not a cryptographic audit. Only create or finalize vaults from trusted files you own; do not finalize untrusted .pbox archives. No independent proof is made of per-entry encryption for arbitrary imported archives.

Passwords are requested by 7-Zip in a dedicated local console rather than the HTML UI, command-line parameters, or database. Users must choose a strong unique passphrase and maintain backups. No integrated password recovery is available.

## What is not protected

- Original and restored plaintext files, backups, thumbnails, caches, and the NTFS Hidden flag.
- The visible .pbox name/path and local SQLite catalog metadata (names, paths, operation results).
- Compromise of the OS, local administrator, malicious processes, compromised dependencies, physical access to an unlocked PC, or concurrent changes to files.
- Unknown vulnerabilities in the experimental Blood runtime, WebView2, 7-Zip and the application.
- Loss of passphrase, disk corruption, accidental deletion, interrupted extraction, large file processing or malicious archive contents.

The application has not established resistance against hostile filesystem races or all Windows reparse point types. It must not be relied on as the sole protection of confidential data.

## Reporting

Use the repository's private vulnerability reporting feature (GitHub Security Advisories), if enabled, or contact the maintainer privately. Do not publish private filenames, actual passwords, personal documents, exploit payloads, or sensitive logs. Supply the version, steps using synthetic files, expected vs. observed behavior, and environment details.

## Dependency integrity

Use official updated dependencies, verify pinned downloads and Microsoft DLL signatures. Never disable antivirus protection to install or run this project. If there is a detection, stop and investigate using the vendor's security reporting workflow; do not redistribute a flagged executable. During development, Microsoft Defender blocked a Neutralino dependency. The desktop host was subsequently replaced with WebView2. Neutralino is not included in the current distribution.

Before any binary release: verify all dependencies, run the full documented QA on a clean Windows system, scan the distribution, publish checksums and consider trusted code signing. A checksum alone is not evidence of absence of malicious code.
