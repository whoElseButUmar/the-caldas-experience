// This helper runs only for the duration of one check. Win32 extracts it from
// Caldas.exe into a fresh directory next to the copy being updated.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

internal static class Update
{
    const string PublicKey = "hLd3sHWAF54jwm7rsv7oLHJEWsxbBIbH3QSbn4ZS/IdXIJwJx31cdIcO0X1cDskYjiaT7O7xg6e1U+zCAfTsXQ==";
    const string Repo = "whoElseButUmar/the-caldas-experience";
    const string Feed = "https://raw.githubusercontent.com/" + Repo + "/main/updates/windows.txt";
    const string Title = "The Caldas Experience";
    const string Invalid = "The update couldn’t be verified. Try checking again later.";
    const int MB = 1024 * 1024;

    static void Require(bool condition)
    {
        if (!condition) throw new InvalidDataException(Invalid);
    }

    internal static Version ReadFeed(string text, bool arm, out string hash)
    {
        // The signed line binds a single stable version to both architectures.
        string[] fields = text.TrimEnd('\r','\n').Split(' ');
        Require(fields.Length == 5 && fields[0] == "caldas-windows-v1" &&
            Regex.IsMatch(fields[1], @"\A(0|[1-9][0-9]{0,3})(\.(0|[1-9][0-9]{0,3})){2}\z") &&
            Regex.IsMatch(fields[2], @"\A[0-9a-f]{64}\z") && Regex.IsMatch(fields[3], @"\A[0-9a-f]{64}\z"));
        byte[] signed = Encoding.ASCII.GetBytes(String.Join(" ", fields, 0, 4));
        byte[] signature = Convert.FromBase64String(fields[4]);
        Require(signature.Length == 64);
        // BCRYPT_ECCPUBLIC_BLOB header for a P-256 verification key, then X and Y.
        byte[] blob = new byte[72];
        new byte[] { 69, 67, 83, 49, 32, 0, 0, 0 }.CopyTo(blob, 0);
        Convert.FromBase64String(PublicKey).CopyTo(blob, 8);
        using (var key = CngKey.Import(blob, CngKeyBlobFormat.EccPublicBlob))
        using (var verifier = new ECDsaCng(key))
        {
            verifier.HashAlgorithm = CngAlgorithm.Sha256;
            Require(verifier.VerifyData(signed, signature));
        }
        hash = fields[arm ? 3 : 2];
        return new Version(fields[1]);
    }

    static void Download(string address, Stream output, int limit)
    {
        var uri = new Uri(address);
        var deadline = Stopwatch.StartNew();
        for (int i = 0; i < 5; ++i)
        {
            Require(uri.Scheme == "https" && uri.IsDefaultPort && uri.UserInfo == "" &&
                (uri.Host == "raw.githubusercontent.com" || uri.Host == "github.com" ||
                 uri.Host == "release-assets.githubusercontent.com" || uri.Host == "objects.githubusercontent.com"));
            var request = (HttpWebRequest)WebRequest.Create(uri);
            request.AllowAutoRedirect = false;
            request.UserAgent = "The-Caldas-Experience-Windows";
            request.Timeout = 20000;
            request.ReadWriteTimeout = 20000;
            request.CachePolicy = new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
            using (var response = (HttpWebResponse)request.GetResponse())
            {
                int status = (int)response.StatusCode;
                if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308)
                {
                    uri = new Uri(uri, response.Headers["Location"]);
                    continue;
                }
                Require(status == 200 && response.ContentLength <= limit);
                using (var input = response.GetResponseStream())
                {
                    var buffer = new byte[65536];
                    int count;
                    while ((count = input.Read(buffer, 0, buffer.Length)) > 0)
                    {
                        limit -= count;
                        Require(limit >= 0 && deadline.Elapsed.TotalMinutes < 5);
                        output.Write(buffer, 0, count);
                    }
                }
                return;
            }
        }
        throw new InvalidDataException(Invalid);
    }

    internal static bool Arm(string file)
    {
        using (var reader = new BinaryReader(File.OpenRead(file)))
        {
            Require(reader.ReadUInt16() == 0x5a4d);
            reader.BaseStream.Position = 60;
            reader.BaseStream.Position = reader.ReadUInt32();
            Require(reader.ReadUInt32() == 0x4550);
            ushort machine = reader.ReadUInt16();
            Require(machine == 0x8664 || machine == 0xaa64);
            return machine == 0xaa64;
        }
    }

    internal static Version AppVersion(string file)
    {
        var v = FileVersionInfo.GetVersionInfo(file);
        Require(v.FileDescription == Title && v.FilePrivatePart == 0);
        return new Version(v.FileMajorPart, v.FileMinorPart, v.FileBuildPart);
    }

    internal static List<string> Stage(Stream stream, string hash, string stage, Version version, bool arm)
    {
        stream.Position = 0;
        using (var sha = SHA256.Create())
            Require(BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant() == hash);
        stream.Position = 0;
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var files = new List<string>();
        Directory.CreateDirectory(Path.Combine(stage, "licenses"));
        using (var archive = new ZipArchive(stream, ZipArchiveMode.Read, true))
        {
            long remaining = 160L * MB;
            Require(archive.Entries.Count <= 100);
            foreach (var entry in archive.Entries)
            {
                string name = entry.FullName.Replace('\\','/');
                Require(Regex.IsMatch(name, @"\A(Caldas\.exe|[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,95}\.dll|LICENSE\.txt|licenses/[a-zA-Z0-9_-]+\.txt)\z"));
                Require(!Regex.IsMatch(Path.GetFileName(name), @"^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])\.", RegexOptions.IgnoreCase));
                Require(names.Add(name) && entry.Length > 0 && entry.Length <= remaining);
                remaining -= entry.Length;
                string path = Path.Combine(stage, name);
                using (var dest = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                using (var src = entry.Open())
                {
                    var buf = new byte[65536];
                    int n;
                    while ((n = src.Read(buf, 0, buf.Length)) != 0)
                    {
                        Require(dest.Length + n <= entry.Length);
                        dest.Write(buf, 0, n);
                    }
                    Require(dest.Length == entry.Length);
                }
                if (name.EndsWith(".dll") || name == "Caldas.exe") Require(Arm(path) == arm);
                if (name != "Caldas.exe") files.Add(name);
            }
        }
        Require(names.Contains("CaldasEngine.dll") && names.Contains("swiftCore.dll") && names.Contains("Caldas.exe"));
        Require(AppVersion(Path.Combine(stage,"Caldas.exe")) == version);
        files.Add("Caldas.exe");
        return files;
    }


    internal static void CheckDirectory(string path)
    {
        Require((File.GetAttributes(path) & FileAttributes.ReparsePoint) == 0);
    }

    static void Clean(string path)
    {
        try { if (Directory.Exists(path)) Directory.Delete(path,true); }
        catch (IOException) {}
        catch (UnauthorizedAccessException) {}
    }

    // Only replace files in this product's package. Leave other portable files in place.
    internal static void Install(string root, string stage, string backup, List<string> files, Func<bool> launch)
    {
        CheckDirectory(root);
        Directory.CreateDirectory(Path.Combine(root, "licenses"));
        CheckDirectory(Path.Combine(root, "licenses"));
        Require(!Directory.Exists(backup));
        Directory.CreateDirectory(Path.Combine(backup, "licenses"));
        var changed = new Stack<string>();
        try
        {
            foreach (string file in files)
            {
                string path = Path.Combine(root, file);
                string source = Path.Combine(stage, file);
                CheckDirectory(source);
                if (File.Exists(path))
                {
                    CheckDirectory(path);
                    File.Replace(source,path,Path.Combine(backup,file));
                }
                else File.Move(source,path);
                changed.Push(file);
            }
            if (!launch()) throw new IOException("The new version didn’t start.");
        }
        catch
        {
            while (changed.Count > 0)
            {
                string name = changed.Pop();
                string old = Path.Combine(backup,name);
                string path = Path.Combine(root,name);
                if (File.Exists(old)) File.Replace(old,path,null);
                else File.Delete(path);
            }
            Clean(backup);
            throw;
        }
        Clean(backup);
    }

    internal static bool Restart(string app, string id)
    {
        using (var ready = new EventWaitHandle(false, EventResetMode.ManualReset, @"Local\Caldas.Ready." + id))
        using (var child = Process.Start(new ProcessStartInfo(app,"--updated=" + id) {
            UseShellExecute = false, WorkingDirectory = Path.GetDirectoryName(app) }))
        {
            for (int i = 0; i < 600; ++i)
            {
                if (child.HasExited) return false;
                if (ready.WaitOne(100)) return !child.WaitForExit(1500);
            }
            // Never replace a running executable if the system is just slow.
            return !child.HasExited;
        }
    }

    static bool Ask(Version version)
    {
        using (var dialog = new Form())
        {
            dialog.Text = Title;
            dialog.StartPosition = FormStartPosition.CenterScreen;
            dialog.FormBorderStyle = FormBorderStyle.FixedDialog;
            dialog.MaximizeBox = dialog.MinimizeBox = false;
            dialog.AutoScaleMode = AutoScaleMode.Font;
            dialog.ClientSize = new System.Drawing.Size(390,125);
            var label = new Label { Left = 16, Top = 15, Width = 358, Height = 60,
                Text = "Version " + version + " is available.\r\n\r\nDownload it from GitHub and restart the pets?" };
            var install = new Button { Text = "Install and Restart", Left = 151, Top = 82,
                Width = 136, Height = 28, DialogResult = DialogResult.OK };
            var later = new Button { Text = "Later", Left = 295, Top = 82,
                Width = 78, Height = 28, DialogResult = DialogResult.Cancel };
            dialog.Controls.AddRange(new Control[] {label,install,later});
            dialog.AcceptButton = install;
            dialog.CancelButton = later;
            return dialog.ShowDialog() == DialogResult.OK;
        }
    }

    static void RecordVersion(string root, Version version)
    {
        try
        {
            using (var key = Registry.CurrentUser.OpenSubKey(
                @"Software\Microsoft\Windows\CurrentVersion\Uninstall\TheCaldasExperience_is1", true))
            {
                if (key != null && String.Equals(key.GetValue("Inno Setup: App Path") as string,root,
                    StringComparison.OrdinalIgnoreCase)) key.SetValue("DisplayVersion",version.ToString());
            }
        }
        catch (Exception) { /* Installation succeeded even if the uninstall entry is read-only. */ }
    }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length != 3 || !Regex.IsMatch(args[1], "^[0-9a-f]{32}$")) return 2;
        string id = args[1];
        bool automatic = args[2] == "auto";
        string work = Path.GetDirectoryName(Application.ExecutablePath);
        if (Path.GetFileName(work) != ".caldas-" + id) return 2;
        string root = Path.GetDirectoryName(work);
        string app = Path.Combine(root, "Caldas.exe");
        string stage = Path.Combine(work, "new");
        string backup = Path.Combine(work, "previous");
        bool installing = false, stopped = false, ownsStage = false;
        Application.EnableVisualStyles();
        try
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            using (var parent = Process.GetProcessById(Int32.Parse(args[0])))
            using (var close = EventWaitHandle.OpenExisting(@"Local\Caldas.Close." + id))
            {
                CheckDirectory(root);
                CheckDirectory(work);
                bool arm = Arm(app);
                Version current = AppVersion(app);
                Version next;
                string hash;
                using (var data = new MemoryStream())
                {
                    Download(Feed,data,1024);
                    next = ReadFeed(Encoding.ASCII.GetString(data.ToArray()),arm,out hash);
                }
                if (parent.HasExited) return 0;
                if (next <= current)
                {
                    if (!automatic) MessageBox.Show("You’re up to date. You have Windows version " + current + ".",Title);
                    return 0;
                }
                if (!automatic && !Ask(next)) return 0;
                installing = true;
                string url = "https://github.com/" + Repo + "/releases/download/windows-v" + next +
                    "/The-Caldas-Experience-" + (arm ? "arm64" : "x64") + ".zip";
                List<string> files;
                using (var zip = new FileStream(Path.Combine(work,"update.zip"), FileMode.CreateNew,
                    FileAccess.ReadWrite,FileShare.None,65536,FileOptions.DeleteOnClose))
                {
                    Download(url,zip,64*MB);
                    Require(!Directory.Exists(stage));
                    ownsStage = true;
                    files = Stage(zip,hash,stage,next,arm);
                }
                if (parent.HasExited) return 0;
                close.Set();
                if (!parent.WaitForExit(60000)) return 1;
                stopped = true;
                bool exclusive;
                using (var gate = new Mutex(false, @"Local\Caldas.DesktopPets",out exclusive))
                {
                    if (!exclusive) return 0;
                    Require(AppVersion(app) == current && Arm(app) == arm);
                    Install(root,stage,backup,files,delegate {
                        gate.Dispose();
                        return Restart(app,id);
                    });
                }
                stopped = false;
                RecordVersion(root,next);
                return 0;
            }
        }
        catch (Exception e)
        {
            if (stopped && !Directory.Exists(backup))
            {
                try { Restart(app,id); } catch (Exception) {}
            }
            if (!automatic || installing)
            {
                string message = e is WebException ? "Couldn’t reach GitHub. Check your connection and try again." :
                    e is InvalidDataException || e is CryptographicException || e is FormatException ? Invalid :
                    "Couldn’t update the pets. Check that the app folder is writable and try again.";
                if (stopped && Directory.Exists(backup)) message = "Couldn't restore all files. Your backup is in " + backup;
                MessageBox.Show(message,Title,MessageBoxButtons.OK,MessageBoxIcon.Warning);
            }
            return 1;
        }
        finally { if (ownsStage) Clean(stage); }
    }
}
