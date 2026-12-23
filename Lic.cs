using System; using System.IO; using System.Net; using System.Security.Cryptography; using System.Text;
static class Lic {
  public static string Sign(string text, string priv) {
    using (var r = new RSACryptoServiceProvider()) { r.PersistKeyInCsp = false; r.FromXmlString(priv);
      var d = Encoding.UTF8.GetBytes(text); return Convert.ToBase64String(d) + "." + Convert.ToBase64String(r.SignData(d, "SHA256")); }
  }
  public static string Open(string signed, string pub) {
    try { var p = signed.Trim().Split(new[] { '.' }); var d = Convert.FromBase64String(p[0]);
      using (var r = new RSACryptoServiceProvider()) { r.PersistKeyInCsp = false; r.FromXmlString(pub);
        return r.VerifyData(d, "SHA256", Convert.FromBase64String(p[1])) ? Encoding.UTF8.GetString(d) : null; }
    } catch { return null; }
  }
  public static string LocalBans { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CenterTweaksKeys", "banned.txt"); } }
  static bool Listed(string list, string id) { return ("," + list.Substring(5) + ",").Contains("," + id + ","); }
  static string Res(string n) { using (var r = new StreamReader(System.Reflection.Assembly.GetExecutingAssembly().GetManifestResourceStream(n))) return r.ReadToEnd().Trim(); }
  static string Mac(string body) {
    using (var h = new HMACSHA256(Convert.FromBase64String(Res("secret.txt"))))
      return (BitConverter.ToUInt64(h.ComputeHash(Encoding.ASCII.GetBytes(body)), 0) % 10000000000UL).ToString("D10");
  }
  public static string Hwid() {
    using (var root = Microsoft.Win32.RegistryKey.OpenBaseKey(Microsoft.Win32.RegistryHive.LocalMachine, Microsoft.Win32.RegistryView.Registry64))
    using (var k = root.OpenSubKey(@"SOFTWARE\Microsoft\Cryptography"))
    using (var h = SHA256.Create()) {
      var guid = (string)k.GetValue("MachineGuid");
      return (BitConverter.ToUInt64(h.ComputeHash(Encoding.ASCII.GetBytes("CT" + guid)), 0) % 1000000000000UL).ToString("D12");
    }
  }
  public static string Make(string expiry, string hwid) {
    var b = new byte[4]; using (var r = new RNGCryptoServiceProvider()) r.GetBytes(b);
    var body = (BitConverter.ToUInt32(b, 0) % 1000000).ToString("D6") + expiry;
    var k = body + Mac(body + hwid);
    return string.Join("-", new[] { k.Substring(0,6), k.Substring(6,6), k.Substring(12,6), k.Substring(18,6) });
  }
  public static string Digits(string key) { var d = new StringBuilder(); foreach (var c in key) if (c >= '0' && c <= '9') d.Append(c); return d.ToString(); }
  public static bool Matches(string key, string hwid) { var k = Digits(key); return k.Length == 24 && Mac(k.Substring(0,14) + hwid) == k.Substring(14); }
  // the ban list address is added to the end of CenterTweaks.exe by KeyMaker
  public static string Stamped(string exe, string pub) {
    var t = Encoding.ASCII.GetString(File.ReadAllBytes(exe)); int i = t.LastIndexOf("CTURL:", StringComparison.Ordinal);
    var u = i < 0 ? null : Open(t.Substring(i + 6), pub);
    return u != null && u.StartsWith("URL:") ? u.Substring(4) : "";
  }
  // returns null when the key is good, otherwise the reason
  public static string Check(string key, string pub, string url, string hwid) {
    if (!Matches(key, hwid)) return "That key is not valid for this PC.";
    var id = Digits(key).Substring(0,6);
    var exp = Digits(key).Substring(6,8);
    if (exp != "00000000" && string.CompareOrdinal(DateTime.UtcNow.ToString("yyyyMMdd"), exp) > 0) return "That key has expired.";
    if (File.Exists(LocalBans)) { var l = Open(File.ReadAllText(LocalBans), pub); if (l != null && Listed(l, id)) return "That key is banned."; }
    if (url != "") {
      try { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        using (var w = new WebClient()) {
          var l = Open(w.DownloadString(url + "?t=" + DateTime.UtcNow.Ticks), pub);
          if (l == null || !l.StartsWith("BANS:")) return "The key server list is not valid.";
          if (Listed(l, id)) return "That key is banned.";
        }
      } catch { return "Could not check the key. Connect to the internet and try again."; }
    }
    return null;
  }
}
