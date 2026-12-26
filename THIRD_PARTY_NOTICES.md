# Third-party components

This source bundle contains the application code, not compiled providers or runtimes. Setup obtains dependencies from their official upstream locations. Review the corresponding upstream licenses before redistributing any built product.

- Blood compiler 0.0.22 — https://github.com/anomalyco/blood — consult the release's LICENSE and THIRD-PARTY-NOTICES.
- 7-Zip — https://www.7-zip.org/ — LGPL, BSD portions and unRAR restrictions apply to its components; review upstream license if redistributing. This project invokes a separately installed 7-Zip.
- SQLite — https://sqlite.org/ — upstream licensing information: https://www.sqlite.org/copyright.html .
- Microsoft WebView2 SDK 1.0.4402.50 and Evergreen Runtime — https://www.nuget.org/packages/Microsoft.Web.WebView2/1.0.4402.50 — Microsoft license terms and redistribution requirements apply. Review before packaging DLLs or runtime.
- Microsoft .NET Framework and LLVM/Visual Studio Build Tools — separate development prerequisites; consult their product licenses.

No Neutralino binary or client is included in this public-source bundle.

A license for the original application source must be explicitly selected by its owner before distribution. MIT is an option for permissive open source; do not treat third-party dependencies as being covered by that choice.
