// GAME_MENU.exe: a small starter for GAME_MENU.bat, which is stored inside it unchanged.
// It puts that file in the user's own app folder (only if a newer one is not already there) and opens it with Windows PowerShell.
// It asks for no administrator rights, downloads nothing and changes no settings. Updates are done by the menu itself.
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("GAME MENU")]
[assembly: AssemblyProduct("GAME MENU")]
[assembly: AssemblyDescription("Starts GAME_MENU.bat - github.com/odayraaad-ai/game-menu")]
[assembly: AssemblyCompany("8go6")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Starter {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowW(string cls, string title);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

  static int Of(byte[] b) { string t = Encoding.ASCII.GetString(b); if (!t.StartsWith("@echo off") || !t.Contains("title GAME MENU")) return 0; Match m = Regex.Match(t, "const int Version = (\\d+);"); return m.Success ? int.Parse(m.Groups[1].Value) : 0; }
  static byte[] Inside() { using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("GAME_MENU.bat")) { byte[] b = new byte[s.Length]; int at = 0, n; while (at < b.Length && (n = s.Read(b, at, b.Length - at)) > 0) at += n; return b; } }

  // The menu file to open: the one already on this PC if it is as new or newer, otherwise the one inside.
  static string Ready() {
    string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GAME_MENU"), app = Path.Combine(dir, "GAME_MENU.bat"); byte[] mine = Inside();
    int have = 0; try { if (File.Exists(app)) have = Of(File.ReadAllBytes(app)); } catch { }
    if (have < Of(mine)) { Directory.CreateDirectory(dir); File.WriteAllBytes(app, mine); } return app;
  }

  static Process Open(string app) {   // the same line the .bat runs, only without the black window
    ProcessStartInfo i = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell\\v1.0\\powershell.exe"),
      "-NoProfile -Command \"$t=[IO.File]::ReadAllText($env:GM_SELF,[Text.Encoding]::UTF8); $p=$t.Split([string[]]@(('#=='+'PS==#'),('#=='+'CS==#')),[StringSplitOptions]::None); $GmCode=$p[2]; . ([ScriptBlock]::Create($p[1]))\"");
    i.UseShellExecute = false; i.CreateNoWindow = true; i.WorkingDirectory = Path.GetDirectoryName(app);
    i.EnvironmentVariables["GM_SELF"] = app; i.EnvironmentVariables["GM_MODE"] = ""; i.EnvironmentVariables["GM_SID"] = ""; i.EnvironmentVariables["GM_RUN"] = ""; return Process.Start(i);
  }

  [STAThread] static void Main() {
    try { SetProcessDPIAware(); } catch { } Application.EnableVisualStyles();
    try {
      Process p = Open(Ready()); Stopwatch w = Stopwatch.StartNew(); float k; using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
      Form f = new Form(); f.FormBorderStyle = FormBorderStyle.None; f.StartPosition = FormStartPosition.CenterScreen; f.ShowInTaskbar = false; f.BackColor = Color.FromArgb(13, 14, 20); f.ClientSize = new Size((int)(360 * k), (int)(120 * k)); f.Text = "Opening the menu";
      Label a = new Label(); a.Text = "GAME MENU"; a.ForeColor = Color.White; a.Font = new Font("Segoe UI", 20, FontStyle.Bold); a.TextAlign = ContentAlignment.BottomCenter; a.SetBounds(0, 0, f.ClientSize.Width, (int)(66 * k)); f.Controls.Add(a);
      Label b = new Label(); b.Text = "\u0644\u062D\u0638\u0629..."; b.ForeColor = Color.FromArgb(176, 134, 255); b.Font = new Font("Segoe UI", 12); b.TextAlign = ContentAlignment.TopCenter; b.SetBounds(0, (int)(70 * k), f.ClientSize.Width, (int)(40 * k)); f.Controls.Add(b);
      System.Windows.Forms.Timer t = new System.Windows.Forms.Timer(); t.Interval = 150; t.Tick += delegate { if (FindWindowW(null, "GAME MENU") != IntPtr.Zero || p.HasExited || w.Elapsed.TotalSeconds > 45) { t.Stop(); f.Close(); } }; t.Start(); Application.Run(f);
    } catch (Exception e) { MessageBox.Show(e.Message, "GAME MENU"); }
  }
}
