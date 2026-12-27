// Windows operator tool. Build as a GUI executable with the installed .NET Framework compiler.
// Only a user-initiated drop supplies text. No browser integration, clipboard or text control.
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;

internal sealed class WhatsAppTransfer : Form
{
    private readonly string destination;
    private readonly string identity;
    private bool busy;

    [DllImport("user32.dll")]
    private static extern bool SetWindowDisplayAffinity(IntPtr window, uint affinity);

    private WhatsAppTransfer(string host, string key)
    {
        destination = host;
        identity = key;
        Text = "Yalla 5roga | Private transfer";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        TopMost = true;
        ClientSize = new Size(380, 196);
        StartPosition = FormStartPosition.Manual;
        Rectangle area = Screen.PrimaryScreen.WorkingArea;
        Location = new Point(area.Right - Width - 20, area.Bottom - Height - 24);
        BackColor = Color.FromArgb(14, 49, 55);
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 11);
        Shown += delegate {
            if (!SetWindowDisplayAffinity(Handle, 0x11)) {
                Text = "Screen exclusion unavailable";
                return;
            }
            AllowDrop = true;
            Invalidate();
        };
        DragEnter += delegate(object sender, DragEventArgs e) {
            e.Effect = !busy && e.Data.GetDataPresent(DataFormats.UnicodeText, false)
                ? DragDropEffects.Copy & e.AllowedEffect : DragDropEffects.None;
        };
        DragDrop += AcceptDrop;
        FormClosing += delegate(object sender, FormClosingEventArgs e) { e.Cancel = busy; };
    }

    private string message;
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        string body = message ?? (AllowDrop
            ? "Drop selected Meta token here\r\n\r\nSends directly to Oracle over SSH.\r\nNo clipboard. No text preview."
            : "Private input disabled");
        TextRenderer.DrawText(e.Graphics, body, Font, new Rectangle(14, 16, 352, 164),
            ForeColor, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter |
            TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
    }

    private static byte[] Encode(string value)
    {
        if (value == null || value.Length > 4096 ||
            !Regex.IsMatch(value, @"\A[A-Za-z0-9._~-]{32,4096}\z"))
            return null;
        return Encoding.ASCII.GetBytes(value);
    }

    private async void AcceptDrop(object sender, DragEventArgs e)
    {
        if (busy || !AllowDrop) return;
        busy = true;
        byte[] bytes = null;
        try {
            bytes = Encode(e.Data.GetData(DataFormats.UnicodeText, false) as string);
            if (bytes == null) {
                message = "Select only the token, then drag it here again.";
                return;
            }
            message = "Sending privately to Oracle…";
            Invalidate();
            bool sent = await Task.Run(() => Send(destination, identity, bytes, false));
            AllowDrop = false;
            message = sent ? "Encrypted on Oracle.\r\nAwaiting validation.\r\n\r\nClose the Meta dialog and this window."
                           : "Transfer failed. Keep the Meta dialog open and report only this status.";
        } catch {
            AllowDrop = false;
            message = "Transfer unavailable. No token displayed.";
        } finally {
            if (bytes != null) Array.Clear(bytes, 0, bytes.Length);
            busy = false;
            Invalidate();
        }
    }

    private static bool Send(string host, string key, byte[] bytes, bool probe)
    {
        string remote = probe ? "test $(wc -c) -eq 64" : "sudo -n /usr/local/sbin/yalla-whatsapp-guard receive";
        var options = new ProcessStartInfo {
            FileName = Path.Combine(Environment.SystemDirectory, @"OpenSSH\ssh.exe"),
            Arguments = "-T -F none -o StrictHostKeyChecking=yes -o BatchMode=yes -o IdentitiesOnly=yes " +
                "-o ForwardAgent=no -o ClearAllForwardings=yes -o ConnectTimeout=12 -o LogLevel=ERROR " +
                "-i \"" + key + "\" ubuntu@" + host + " \"" + remote + "\"",
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
            RedirectStandardOutput = true, RedirectStandardError = true
        };
        using (var child = Process.Start(options)) {
            child.StandardInput.BaseStream.Write(bytes, 0, bytes.Length);
            child.StandardInput.BaseStream.Close();
            if (!child.WaitForExit(30000)) {
                child.Kill();
                return false;
            }
            return child.ExitCode == 0;
        }
    }

    [STAThread]
    private static int Main(string[] args)
    {
        try {
            IPAddress parsed;
            if (args.Length < 2 || args.Length > 3 || !IPAddress.TryParse(args[0], out parsed)
                || parsed.ToString() != args[0] || !File.Exists(args[1]) || args[1].Contains("\"")) return 2;
            if (args.Length == 3) {
                if (args[2] != "--probe" || Encode("invalid") != null || Encode(new string('a', 64) + "\n") != null) return 3;
                return Send(args[0], args[1], Encode(new string('a', 64)), true) ? 0 : 4;
            }
            Application.EnableVisualStyles();
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
            Application.Run(new WhatsAppTransfer(args[0], args[1]));
            return 0;
        } catch { return 1; }
    }
}
