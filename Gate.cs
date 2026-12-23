using System; using System.IO; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Text;
using System.Diagnostics; using System.Runtime.InteropServices; using System.Windows.Forms;

class SmoothButton : Button {
  float k; bool over; readonly Timer t = new Timer { Interval = 15 };
  public SmoothButton() {
    SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
    Cursor = Cursors.Hand;
    t.Tick += (s,e) => { k = Math.Max(0, Math.Min(1, k + (over ? .12f : -.1f))); Invalidate(); if (k == (over ? 1 : 0)) t.Stop(); };
  }
  protected override void OnMouseEnter(EventArgs e) { over = true; t.Start(); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { over = false; t.Start(); base.OnMouseLeave(e); }
  public static GraphicsPath Round(RectangleF r, float d) {
    var p = new GraphicsPath(); p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
    p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
  }
  protected override void OnPaint(PaintEventArgs e) {
    var g = e.Graphics; g.Clear(Parent.BackColor); g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
    g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
    var fill = Color.FromArgb((int)(30 + 40*k), (int)(120 + 40*k), 255);
    using (var p = Round(new RectangleF(1, 1, Width - 2, Height - 2), 16)) using (var b = new SolidBrush(fill)) g.FillPath(b, p);
    using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center }) g.DrawString(Text, Font, Brushes.White, ClientRectangle, sf);
  }
}

static class Gate {
  [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  static readonly Color Bg = Color.FromArgb(8,10,16), Card = Color.FromArgb(18,24,40), Blue = Color.FromArgb(30,120,255);
  const double Solid = 0.93;

  // a borderless text box sitting on a rounded, outlined card
  static TextBox Field(Form f, Rectangle r, bool lines) {
    var p = new Panel { Bounds = r, BackColor = Bg };
    var t = new TextBox { BorderStyle = BorderStyle.None, BackColor = Card, ForeColor = Color.White, Multiline = lines,
      Bounds = new Rectangle(12, lines ? 10 : (r.Height - 18) / 2, r.Width - 24, lines ? r.Height - 20 : 18) };
    p.Paint += (s,e) => { e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
      using (var path = SmoothButton.Round(new RectangleF(1, 1, r.Width - 3, r.Height - 3), 16))
      using (var b = new SolidBrush(Card)) using (var pen = new Pen(t.Focused ? Blue : Color.FromArgb(40,62,110), 1.6f)) { e.Graphics.FillPath(b, path); e.Graphics.DrawPath(pen, path); } };
    t.Enter += (s,e) => p.Invalidate(); t.Leave += (s,e) => p.Invalidate();
    p.Controls.Add(t); f.Controls.Add(p); return t;
  }

  static void Animate(int ms, Action<double> step, Action done) {
    var w = Stopwatch.StartNew(); var t = new Timer { Interval = 10 };
    t.Tick += (s,e) => { var x = Math.Min(1.0, w.ElapsedMilliseconds / (double)ms); step(1 - Math.Pow(1 - x, 3));
      if (x >= 1) { t.Stop(); t.Dispose(); if (done != null) done(); } };
    t.Start();
  }

  public static bool Pass(string dir, string pub) {
    try { File.Delete(Path.Combine(dir, "license.txt")); } catch {}
    var url = Lic.Stamped(Application.ExecutablePath, pub);
    var hwid = Lic.Hwid();
    var f = new Form { Text = "Center Tweaks", ClientSize = new Size(460,296), BackColor = Bg, ForeColor = Color.White, Opacity = 0,
      StartPosition = FormStartPosition.CenterScreen, FormBorderStyle = FormBorderStyle.FixedSingle, MaximizeBox = false,
      Font = new Font("Segoe UI", 10, FontStyle.Bold), Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) };
    // dark title bar with a blue outline (Windows colors are 0x00BBGGRR)
    f.HandleCreated += (s,e) => { try { foreach (var a in new[] { new[]{20,1}, new[]{35,0x00100A08}, new[]{36,0x00FF781E}, new[]{34,0x00FF781E} }) { int v = a[1]; DwmSetWindowAttribute(f.Handle, a[0], ref v, 4); } } catch {} };
    var title = new Label { Text = "ENTER YOUR KEY", ForeColor = Blue, Font = new Font("Segoe UI", 20, FontStyle.Bold), TextAlign = ContentAlignment.MiddleCenter, Bounds = new Rectangle(0,16,460,50) };
    f.Controls.Add(title);
    var box = Field(f, new Rectangle(30,80,400,60), true);
    var go = new SmoothButton { Text = "ACTIVATE", Bounds = new Rectangle(130,154,200,40) };
    var msg = new Label { Bounds = new Rectangle(10,202,440,36), TextAlign = ContentAlignment.MiddleCenter, ForeColor = Color.Orange };
    var id = Field(f, new Rectangle(30,246,280,38), false); id.Text = "PC ID: " + hwid; id.ReadOnly = true; id.TabStop = false; id.BackColor = Card;
    var copy = new SmoothButton { Text = "COPY ID", Bounds = new Rectangle(320,246,110,38) };
    copy.Click += (s,e) => { try { Clipboard.SetText(hwid); msg.Text = "PC ID copied."; } catch { msg.Text = "Could not copy. Select the ID and press Ctrl+C."; } };
    go.Click += (s,e) => {
      var key = box.Text.Replace("\r","").Replace("\n","").Trim(); var why = Lic.Check(key, pub, url, hwid);
      if (why != null) { msg.Text = why; return; }
      go.Enabled = false; var top = f.Top;
      Animate(300, x => { f.Opacity = Solid * (1 - x); f.Top = top - (int)(20 * x); }, () => f.DialogResult = DialogResult.OK);
    };
    f.Controls.AddRange(new Control[] { go, msg, copy });
    f.Shown += (s,e) => { var top = f.Top; f.Activate(); box.Focus(); Animate(500, x => { f.Opacity = Solid * x; f.Top = top + (int)(30 * (1 - x)); }, null); };
    return f.ShowDialog() == DialogResult.OK;
  }
}
