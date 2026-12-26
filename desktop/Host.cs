using System;
using System.Collections;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace PandoraDesktop {
    static class Program {
        [STAThread]
        static int Main() {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            try {
                using (var form = new MainWindow()) Application.Run(form);
                return 0;
            } catch (Exception e) {
                MessageBox.Show(e.Message, "Pandora's Box - inicio", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }

    sealed class MainWindow : Form {
        const string Host = "pandora.local";
        const string Home = "https://pandora.local/index.html";
        readonly string root, engine, sqlite, catalog, ui;
        readonly WebView2 view = new WebView2();
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = 1024 * 1024 * 8, RecursionLimit = 32 };
        readonly HashSet<string> operations = new HashSet<string>(StringComparer.Ordinal) {
            "snapshot", "doctor", "create", "verify", "list", "extract", "hide", "show", "forget_vault", "forget_visibility"
        };
        readonly HashSet<string> interactive = new HashSet<string>(StringComparer.Ordinal) { "create", "verify", "list", "extract" };
        bool busy, ready;

        public MainWindow() {
            var home = Path.GetFullPath(AppDomain.CurrentDomain.BaseDirectory);
            root = Directory.GetParent(home.TrimEnd(Path.DirectorySeparatorChar)).FullName;
            engine = Path.Combine(root, "engine", "bin", "pandora.exe");
            sqlite = Path.Combine(root, "engine", "bin", "sqlite3.exe");
            ui = Path.Combine(home, "ui");
            catalog = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PandoraBoxDesktop", "catalog");
            if (!File.Exists(engine) || !File.Exists(sqlite) || !File.Exists(Path.Combine(ui, "index.html")))
                throw new InvalidOperationException("Faltan el motor, SQLite o el frontend. Ejecuta el script de instalación.");
            Directory.CreateDirectory(catalog);
            Text = "Pandora's Box";
            Size = new Size(1360, 900);
            MinimumSize = new Size(820, 600);
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(20, 23, 31);
            view.Dock = DockStyle.Fill;
            Controls.Add(view);
            Shown += async (s, e) => await Initialize();
            FormClosing += (s, e) => {
                if (busy) { e.Cancel = true; MessageBox.Show(this, "Completa o cierra primero la consola de la operación.", Text); }
            };
        }

        static bool LocalResource(string value) {
            Uri u;
            return Uri.TryCreate(value, UriKind.Absolute, out u) &&
                u.Scheme == "https" && u.Host == Host && u.IsDefaultPort && String.IsNullOrEmpty(u.UserInfo);
        }
        static bool LocalPage(string value) {
            Uri u;
            return LocalResource(value) && Uri.TryCreate(value, UriKind.Absolute, out u) &&
                u.AbsolutePath == "/index.html" && String.IsNullOrEmpty(u.Query);
        }

        async Task Initialize() {
            try {
                string data = Path.Combine(Path.GetDirectoryName(catalog), "webview");
                var env = await CoreWebView2Environment.CreateAsync(null, data);
                await view.EnsureCoreWebView2Async(env);
                var core = view.CoreWebView2;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.AreHostObjectsAllowed = false;
                core.Settings.IsWebMessageEnabled = true;
                core.Settings.IsStatusBarEnabled = false;
                core.SetVirtualHostNameToFolderMapping(Host, ui, CoreWebView2HostResourceAccessKind.DenyCors);
                core.NavigationStarting += (s, e) => { if (!LocalPage(e.Uri)) e.Cancel = true; };
                core.FrameNavigationStarting += (s, e) => { e.Cancel = true; };
                core.NewWindowRequested += (s, e) => { e.Handled = true; };
                core.PermissionRequested += (s, e) => { e.State = CoreWebView2PermissionState.Deny; };
                core.DownloadStarting += (s, e) => { e.Cancel = true; };
                core.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
                core.WebResourceRequested += (s, e) => {
                    if (!LocalResource(e.Request.Uri)) e.Response = env.CreateWebResourceResponse(
                        new MemoryStream(new byte[0]), 403, "Forbidden", "Content-Type: text/plain");
                };
                core.WebMessageReceived += OnMessage;
                ready = true;
                core.Navigate(Home);
            } catch (Exception ex) {
                MessageBox.Show(this, "No se pudo iniciar WebView2: " + ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                Close();
            }
        }

        static string Value(Dictionary<string, object> request, string key) {
            object value;
            return request.TryGetValue(key, out value) && value is string ? (string)value : "";
        }
        static bool SafePath(string path) {
            if (String.IsNullOrEmpty(path) || path.Length > 4000 || !Regex.IsMatch(path, @"^[A-Za-z]:[\\/]")) return false;
            if (path.Length <= 3 || path.EndsWith("\\") || path.EndsWith("/")) return false;
            if (Regex.IsMatch(path.Substring(2), "[\\x00-\\x1f\\x7f<>:\"|?*]")) return false;
            foreach (var part in path.Split('\\', '/')) if (part == "." || part == "..") return false;
            return true;
        }

        void Reply(string id, bool ok, object result, string error) {
            if (!ready || IsDisposed || view.CoreWebView2 == null || !LocalPage(view.CoreWebView2.Source)) return;
            view.CoreWebView2.PostWebMessageAsJson(json.Serialize(new { id = id, ok = ok, value = result, error = error }));
        }

        async void OnMessage(object sender, CoreWebView2WebMessageReceivedEventArgs args) {
            if (!ready || !LocalPage(args.Source) || !LocalPage(view.CoreWebView2.Source)) return;
            string id = "";
            bool acquired = false;
            try {
                string raw = args.WebMessageAsJson;
                if (raw.Length > 16000) return;
                var req = json.Deserialize<Dictionary<string, object>>(raw);
                if (req == null) return;
                id = Value(req, "id");
                if (!Regex.IsMatch(id, "^[0-9a-f]{32}$")) return;
                string method = Value(req, "method");
                if (busy) { Reply(id, false, null, "Hay una operación en curso."); return; }
                busy = true;
                acquired = true;
                if (method == "hello") {
                    Reply(id, true, Path.Combine(catalog, "pandora.sqlite3"), null);
                } else if (method == "choose") {
                    string kind = Value(req, "kind"), result = "";
                    if (kind == "folder") {
                        using (var picker = new FolderBrowserDialog { Description = "Seleccionar carpeta", ShowNewFolderButton = false }) {
                            if (picker.ShowDialog(this) == DialogResult.OK) result = picker.SelectedPath;
                        }
                    } else if (kind == "file") {
                        using (var picker = new OpenFileDialog { Title = "Seleccionar archivo", CheckFileExists = true, Multiselect = false }) {
                            if (picker.ShowDialog(this) == DialogResult.OK) result = picker.FileName;
                        }
                    } else throw new InvalidOperationException("Selector no permitido.");
                    Reply(id, true, result, null);
                } else if (method == "copyCatalog") {
                    Clipboard.SetText(Path.Combine(catalog, "pandora.sqlite3"));
                    Reply(id, true, "", null);
                } else if (method == "rpc") {
                    string op = Value(req, "action"), target = Value(req, "target");
                    if (!operations.Contains(op)) throw new InvalidOperationException("Operación no permitida.");
                    if (op == "snapshot" || op == "doctor") {
                        if (target != "") throw new InvalidOperationException("Destino no permitido.");
                    } else if (!SafePath(target)) throw new InvalidOperationException("Ruta no válida.");
                    string result = await Task.Run(() => interactive.Contains(op) ?
                        RunInteractive(op, target, id) : RunRpc(op, target, id));
                    Reply(id, true, result, null);
                } else throw new InvalidOperationException("Método no permitido.");
            } catch (Exception) {
                if (id.Length == 32) Reply(id, false, null, "Operación no confirmada. Revisa la consola y Actividad.");
            } finally { if (acquired) busy = false; }
        }

        string RunRpc(string action, string target, string id) {
            var start = new ProcessStartInfo(engine, "ui-rpc") {
                WorkingDirectory = root, UseShellExecute = false, CreateNoWindow = true,
                RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8
            };
            using (var p = Process.Start(start)) {
                if (p == null) throw new InvalidOperationException("Motor no disponible.");
                var stdout = p.StandardOutput.ReadToEndAsync();
                var stderr = p.StandardError.ReadToEndAsync();
                byte[] bytes = Encoding.UTF8.GetBytes(String.Join("\n", new[] { action, target, id, catalog }));
                p.StandardInput.BaseStream.Write(bytes, 0, bytes.Length);
                p.StandardInput.BaseStream.Close();
                if (!p.WaitForExit(90000)) { try { p.Kill(); } catch {} throw new TimeoutException(); }
                Task.WaitAll(stdout, stderr);
                if (p.ExitCode != 0) throw new InvalidOperationException("El motor rechazó la operación.");
                return stdout.Result;
            }
        }

        Dictionary<string, string> RequestEnvironment(string action, string target, string id) {
            var vars = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (DictionaryEntry pair in Environment.GetEnvironmentVariables()) {
                string key = Convert.ToString(pair.Key);
                if (!String.IsNullOrEmpty(key) && key.IndexOf('=') < 0) vars[key] = Convert.ToString(pair.Value);
            }
            vars["PANDORA_UI_ACTION"] = action;
            vars["PANDORA_UI_TARGET"] = target;
            vars["PANDORA_UI_ID"] = id;
            vars["PANDORA_DATA_DIR"] = catalog;
            vars["PANDORA_SQLITE"] = sqlite;
            return vars;
        }

        string RunInteractive(string action, string target, string id) {
            var vars = RequestEnvironment(action,target,id);
            uint exit;
            try { exit = NewConsole.Run(engine, root, "ui-console", vars); }
            finally {
                // The operation may have been interrupted by closing its console.
                var psi = new ProcessStartInfo(engine, "ui-console-cleanup") {
                    WorkingDirectory = root, UseShellExecute = false, CreateNoWindow = true,
                    RedirectStandardOutput = true, RedirectStandardError = true
                };
                foreach (var v in vars) psi.EnvironmentVariables[v.Key] = v.Value;
                using (var p = Process.Start(psi)) {
                    if (p == null) throw new InvalidOperationException();
                    var o = p.StandardOutput.ReadToEndAsync(); var e = p.StandardError.ReadToEndAsync();
                    if (!p.WaitForExit(30000)) { try { p.Kill(); } catch {} throw new TimeoutException(); }
                    Task.WaitAll(o, e);
                    if (p.ExitCode != 0) throw new InvalidOperationException("No se pudo confirmar la actividad.");
                }
            }
            if (exit != 0) throw new InvalidOperationException("Operación cancelada o fallida.");
            return "";
        }
    }

    static class NewConsole {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct StartupInfo {
            public uint cb;
            public string lpReserved, lpDesktop, lpTitle;
            public uint dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
            public ushort wShowWindow, cbReserved2;
            public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
        }
        [StructLayout(LayoutKind.Sequential)]
        struct ProcessInfo {
            public IntPtr hProcess, hThread;
            public uint dwProcessId, dwThreadId;
        }
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
        static extern bool CreateProcessW(string applicationName, StringBuilder commandLine, IntPtr processAttrs,
            IntPtr threadAttrs, bool inheritHandles, uint creationFlags, IntPtr environment, string directory,
            ref StartupInfo startup, out ProcessInfo process);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetExitCodeProcess(IntPtr handle, out uint exit);
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr handle);

        public static uint Run(string executable, string root, string fixedVerb, Dictionary<string,string> variables) {
            if (fixedVerb != "ui-console") throw new InvalidOperationException();
            var sorted = new SortedDictionary<string,string>(variables, StringComparer.OrdinalIgnoreCase);
            var block = new StringBuilder();
            foreach (var pair in sorted) block.Append(pair.Key).Append('=').Append(pair.Value).Append('\0');
            block.Append('\0');
            IntPtr env = Marshal.StringToHGlobalUni(block.ToString());
            var si = new StartupInfo { cb = (uint)Marshal.SizeOf(typeof(StartupInfo)), lpTitle = "Pandora's Box - operación segura" };
            ProcessInfo pi;
            try {
                // Explicit app path, no shell, no inherited input handles, dedicated console.
                if (!CreateProcessW(executable, new StringBuilder("\"" + executable + "\" " + fixedVerb),
                    IntPtr.Zero, IntPtr.Zero, false, 0x00000010 | 0x00000400, env, root, ref si, out pi))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
            } finally { Marshal.FreeHGlobal(env); }
            try {
                if (WaitForSingleObject(pi.hProcess, 0xffffffff) != 0) throw new Win32Exception(Marshal.GetLastWin32Error());
                uint exit;
                if (!GetExitCodeProcess(pi.hProcess, out exit)) throw new Win32Exception(Marshal.GetLastWin32Error());
                return exit;
            } finally { CloseHandle(pi.hThread); CloseHandle(pi.hProcess); }
        }
    }
}
