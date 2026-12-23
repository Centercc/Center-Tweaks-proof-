using System;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;
[assembly: AssemblyTitle("Center Tweaks")]
[assembly: AssemblyProduct("Center Tweaks")]

static class App {
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

  static byte[] Res(string name) {
    using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name)) {
      var m = new MemoryStream(); s.CopyTo(m); return m.ToArray();
    }
  }

  [STAThread]
  static void Main() {
    try {
      SetProcessDPIAware();
      var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "FortniteBoost");
      Directory.CreateDirectory(dir);
      Application.EnableVisualStyles();
      if (!Gate.Pass(dir, System.Text.Encoding.UTF8.GetString(Res("public.xml")))) return;
      try { File.WriteAllBytes(Path.Combine(dir, "Wub.exe"), Res("wub.exe")); } catch (IOException) {}
      Environment.SetEnvironmentVariable("SELF", Application.ExecutablePath);
      Environment.SetEnvironmentVariable("PSExecutionPolicyPreference", "Bypass");

      var sma = Assembly.Load("System.Management.Automation, Version=3.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35");
      dynamic rs = sma.GetType("System.Management.Automation.Runspaces.RunspaceFactory", true)
        .GetMethod("CreateRunspace", Type.EmptyTypes).Invoke(null, null);
      object r = rs;
      r.GetType().GetProperty("ApartmentState").SetValue(r, System.Threading.ApartmentState.STA, null);
      var opt = r.GetType().GetProperty("ThreadOptions");
      opt.SetValue(r, Enum.Parse(opt.PropertyType, "UseCurrentThread"), null);
      rs.Open();
      dynamic ps = sma.GetType("System.Management.Automation.PowerShell", true)
        .GetMethod("Create", Type.EmptyTypes).Invoke(null, null);
      ps.Runspace = rs;
      ps.AddScript(new StreamReader(new MemoryStream(Res("boost.ps1")), System.Text.Encoding.UTF8).ReadToEnd());
      ps.Invoke();
      rs.Close();
    } catch (Exception e) {
      MessageBox.Show("Could not start: " + e.Message, "Center Tweaks");
    }
  }
}
