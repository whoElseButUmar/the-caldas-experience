using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;

internal static class UpdateChecks
{
    static void Assert(bool condition)
    {
        if (!condition) throw new Exception("Update check failed.");
    }
    static void Reject(Action action)
    {
        try { action(); }
        catch (InvalidDataException) { return; }
        throw new Exception("Invalid update was accepted.");
    }

    static string Digest(Stream zip)
    {
        zip.Position = 0;
        using (var sha = SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(zip)).Replace("-","").ToLowerInvariant();
    }

    static void Test(string file, string record, string root)
    {
        string x, arm;
        Assert(Update.ReadFeed(record,false,out x) == new Version(2,0,0));
        Assert(Update.ReadFeed(record,true,out arm) == new Version(2,0,0));
        Assert(x != arm && x == record.Split(' ')[2] && arm == record.Split(' ')[3]);
        Reject(delegate { Update.ReadFeed(record.Replace("2.0.0","3.0.0"),false,out x); });
        Reject(delegate { Update.ReadFeed(record.Replace("2.0.0","2.0.0-rc1"),false,out x); });
        Reject(delegate { Update.ReadFeed(record.Replace(arm,new string('0',64)),true,out x); });
        string stage = Path.Combine(root,"new"), backup = Path.Combine(root,"old");
        bool isArm = Update.Arm(file);
        Version version = Update.AppVersion(file);
        string exe = Path.Combine(root,"Caldas.exe");
        string engine = Path.Combine(root,"CaldasEngine.dll");
        string data = Path.Combine(root,"notes.txt");
        File.WriteAllText(exe,"previous");
        File.WriteAllText(engine,"previous");
        File.WriteAllText(data,"unrelated");
        using (var zip = new MemoryStream())
        {
            using (var archive = new ZipArchive(zip, ZipArchiveMode.Create,true))
            foreach (string name in new [] {"Caldas.exe","CaldasEngine.dll","swiftCore.dll"})
            {
                using (var output = archive.CreateEntry(name).Open())
                using (var input = File.OpenRead(Path.Combine(Path.GetDirectoryName(file),name)))
                    input.CopyTo(output);
            }
            string hash = Digest(zip);
            Reject(delegate { Update.Stage(zip,"invalid",stage,version,isArm); });
            Reject(delegate { Update.Stage(zip,hash,stage+"-wrong",version,!isArm); });
            Reject(delegate { Update.Stage(zip,hash,stage+"-version",new Version(0,1,0),isArm); });
            foreach (int attempt in new [] {0,1,2})
            {
                string folder = stage+attempt;
                List<string> files = Update.Stage(zip,hash,folder,version,isArm);
                using (var lockFile = attempt == 0 ? File.Open(exe,FileMode.Open,FileAccess.Read,FileShare.None) : null)
                {
                    try {
                        Update.Install(root,folder,backup,files,delegate { return attempt == 2; });
                        Assert(attempt == 2);
                    }
                    catch (IOException) { Assert(attempt != 2); }
                }
                if (attempt != 2)
                {
                    Assert(File.ReadAllText(exe) == "previous" && File.ReadAllText(engine) == "previous");
                    Assert(!File.Exists(Path.Combine(root,"swiftCore.dll")));
                }
                Assert(File.ReadAllText(data) == "unrelated" && !Directory.Exists(backup));
            }
            Assert(Update.AppVersion(exe) == version);
        }
        using (var bad = new MemoryStream())
        {
            using (var archive = new ZipArchive(bad, ZipArchiveMode.Create,true))
                using (var entry = archive.CreateEntry("../notes.txt").Open()) entry.WriteByte(1);
            Reject(delegate { Update.Stage(bad,Digest(bad),stage,version,isArm); });
            Assert(File.ReadAllText(data) == "unrelated");
        }
        Console.WriteLine("Passed signed feed, tampering, architecture, ZIP paths, locked files, rollback and replacement.");
    }

    static int Main(string[] args)
    {
        string root = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"Caldas check "+Guid.NewGuid())).FullName;
        try { Test(Path.GetFullPath(args[0]),File.ReadAllText(args[1]),root); return 0; }
        catch (Exception error) { Console.Error.WriteLine(error); return 1; }
        finally { Directory.Delete(root,true); }
    }
}
