# release-start-windows.ps1: starts one program for release-start-windows.sh, which says why and judges the answer.
# Windows PowerShell 5.1, and so C# 5.
#
# The program's profile (USERPROFILE, TEMP, TMP) is a new, empty folder in Temp below the account's local application
# data, asked of Windows itself, and not below RUNNER_TEMP: on GitHub's Windows runners other accounts may change
# names on that drive, and a program may refuse to keep its files below such a name. Just before the start every name
# from the top of the drive down to the folder is judged by the rule of birdtable/go-files' package trust: only the
# runner's account, the system, the administrators and TrustedInstaller may own or change them. The folder is removed
# afterwards, and no link in it is followed.
#
# The answer is the one line on stdout: "exit 0x<8 hex digits>", all 32 bits of the exit code; "running", when the
# program had not ended after -Seconds, and was then ended; "refused <n>", when Windows would not run it, with its
# error's number; "unsafe <why>", when the profile folder or a name above it is not safe from other accounts, and the
# program was not started. The first 8192 bytes the program printed go to the file -Log, and never to stdout. On
# stderr, "profile: <folder>" names the folder and "warning: <text>" says that it could not be removed.
param(
  [Parameter(Mandatory = $true)][string]$Program,
  [Parameter(Mandatory = $true)][string]$Work,
  [Parameter(Mandatory = $true)][string]$Log,
  [Parameter(Mandatory = $true)][int]$Seconds
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class ReleaseStart {
  [DllImport("kernel32.dll")]
  static extern uint SetErrorMode(uint mode);

  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint how, uint flags, IntPtr template);

  [StructLayout(LayoutKind.Sequential)]
  struct TagInfo { public uint Attributes; public uint Tag; }

  [DllImport("kernel32.dll", SetLastError = true)]
  static extern bool GetFileInformationByHandleEx(SafeFileHandle h, int what, out TagInfo info, uint size);

  [DllImport("advapi32.dll", SetLastError = true)]
  static extern bool GetKernelObjectSecurity(SafeFileHandle h, uint what, byte[] descriptor, uint size, out uint needed);

  // go-files' writeClass: the rights by which a name, or what is in it, can be changed.
  const uint WriteClass = 0x2 | 0x4 | 0x10 | 0x40 | 0x100 | 0x10000 | 0x40000 | 0x80000 | 0x2000000 | 0x10000000 | 0x40000000;
  const uint AddFolder = 0x4;

  // Judge gives why the folder, or a name above it, is not safe from other accounts, or null when all are. What it
  // cannot read is not safe.
  public static string Judge(string folder) {
    List<string> names = new List<string>();
    for (DirectoryInfo d = new DirectoryInfo(folder); d != null; d = d.Parent) names.Insert(0, d.FullName);
    for (int i = 0; i < names.Count; i++) {
      string why;
      try { why = JudgeName(names[i], i == names.Count - 1); }
      catch (Exception e) { why = "cannot be read: " + Regex.Replace(e.Message, @"\s+", " ").Trim(); }
      if (why != null) return names[i] + " " + why;
    }
    return null;
  }

  static bool Trusted(SecurityIdentifier sid) {
    string s = sid.Value;
    return s == WindowsIdentity.GetCurrent().User.Value || s == "S-1-5-18" || s == "S-1-5-32-544" ||
      s == "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464";
  }

  static string JudgeName(string name, bool last) {
    // READ_CONTROL and FILE_READ_ATTRIBUTES, all sharing, OPEN_EXISTING; on a link itself, and on a folder.
    using (SafeFileHandle h = CreateFileW(name, 0x20080, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero)) {
      if (h.IsInvalid) throw new Win32Exception();
      TagInfo info;
      if (!GetFileInformationByHandleEx(h, 9, out info, 8)) throw new Win32Exception();
      if ((info.Attributes & 0x400) != 0) return "is a link or a junction";
      uint needed;
      // The owner and the access list, as they are stored: nothing here merges or drops an entry.
      GetKernelObjectSecurity(h, 5, null, 0, out needed);
      byte[] b = new byte[needed];
      if (needed == 0 || !GetKernelObjectSecurity(h, 5, b, needed, out needed)) throw new Win32Exception();
      RawSecurityDescriptor sd = new RawSecurityDescriptor(b, 0);
      if (sd.Owner == null) return "has no owner";
      if (!Trusted(sd.Owner)) return "has the owner " + sd.Owner.Value;
      if (sd.DiscretionaryAcl == null) return "has no access list, which lets anyone change it";
      foreach (GenericAce a in sd.DiscretionaryAcl) {
        if (a.AceType != AceType.AccessAllowed && a.AceType != AceType.AccessDenied)
          return "has an access entry of type " + (int)a.AceType + ", which is not read here";
        if (a.AceType == AceType.AccessDenied) continue;
        CommonAce c = (CommonAce)a;
        uint mask = unchecked((uint)c.AccessMask);
        // An entry that is inherit-only says nothing about its own folder. On the last one it is judged all the same,
        // as what the program makes there gets it.
        if ((mask & WriteClass) == 0 || !last && (a.AceFlags & AceFlags.InheritOnly) != 0) continue;
        // To add a folder beside the next name changes nothing on the way to the program's.
        if (!last && (mask & WriteClass) == AddFolder) continue;
        string sid = c.SecurityIdentifier.Value;
        if (Trusted(c.SecurityIdentifier) || Regex.IsMatch(sid, "^S-1-15-[23]-")) continue;
        return "lets " + sid + " change it, with the rights 0x" + mask.ToString("x");
      }
    }
    return null;
  }

  // Remove removes a folder and what is in it. A link is removed as a link: what it points at stays.
  public static void Remove(FileSystemInfo at) {
    bool link = (at.Attributes & FileAttributes.ReparsePoint) != 0;
    DirectoryInfo dir = at as DirectoryInfo;
    if (dir != null && !link) foreach (FileSystemInfo inner in dir.GetFileSystemInfos()) Remove(inner);
    if (!link) at.Attributes = FileAttributes.Normal;
    at.Delete();
  }

  // Keep reads a stream to its end, so that the program never waits on a full pipe, and keeps its first bytes.
  static Thread Keep(Stream from, MemoryStream kept) {
    Thread t = new Thread(delegate() {
      byte[] b = new byte[4096];
      int n;
      try {
        while ((n = from.Read(b, 0, b.Length)) > 0) {
          lock (kept) { kept.Write(b, 0, (int)Math.Min(n, 8192 - kept.Length)); }
        }
      } catch (Exception) { }
    });
    t.IsBackground = true;
    t.Start();
    return t;
  }

  public static string Run(string program, string work, string log, int seconds, IDictionary<string, string> env) {
    // A program inherits this: with it a DLL that is not there ends the program with its code. Without it Windows
    // may show a dialog, which nobody closes, and the program would only read as still running.
    SetErrorMode(0x0001 | 0x0002 | 0x8000);
    ProcessStartInfo info = new ProcessStartInfo(program, "--version");
    info.WorkingDirectory = work;
    info.UseShellExecute = false;
    info.CreateNoWindow = true;
    info.RedirectStandardInput = true;
    info.RedirectStandardOutput = true;
    info.RedirectStandardError = true;
    info.EnvironmentVariables.Clear();
    foreach (KeyValuePair<string, string> v in env) info.EnvironmentVariables[v.Key] = v.Value;
    MemoryStream kept = new MemoryStream();
    string answer;
    // .NET Framework opens the program's input with the console's encoding, and writes that one's byte order mark to
    // it at once: on a console set to UTF-8, three bytes where there is to be no input. This is UTF-8 without one.
    if (Console.InputEncoding.GetPreamble().Length > 0) Console.InputEncoding = new UTF8Encoding(false);
    using (Process p = new Process()) {
      p.StartInfo = info;
      try { p.Start(); } catch (Win32Exception e) { return "refused " + e.NativeErrorCode; }
      Thread one = Keep(p.StandardOutput.BaseStream, kept);
      Thread two = Keep(p.StandardError.BaseStream, kept);
      try { p.StandardInput.Close(); } catch (IOException) { }
      if (p.WaitForExit(seconds * 1000)) {
        answer = "exit 0x" + unchecked((uint)p.ExitCode).ToString("X8");
      } else {
        answer = "running";
        // By the handle this process holds, so never another program that took its number.
        try { p.Kill(); } catch (InvalidOperationException) { } catch (Win32Exception) { }
        p.WaitForExit(5000);
      }
      // A program it left behind may hold the pipes open: what was printed by then is what is kept.
      one.Join(2000);
      two.Join(2000);
    }
    lock (kept) { File.WriteAllBytes(log, kept.ToArray()); }
    return answer;
  }
}
'@

# From Windows itself, not from the runner's environment.
$system = [Environment]::SystemDirectory
$windows = [Environment]::GetFolderPath([Environment+SpecialFolder]::Windows)
if (-not $system -or -not $windows) { throw 'Windows gives no system folder' }
# The whole PATH: a folder more could hold a DLL that a user's system lacks.
$path = "$system;$windows"

$local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
if (-not $local) { throw 'Windows gives no local application data folder' }
$base = Join-Path $local 'Temp'
$folder = Join-Path $base ('release-start.' + [IO.Path]::GetRandomFileName())

$vars = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$vars['PATH'] = $path
$vars['SystemRoot'] = $windows
$vars['USERPROFILE'] = $folder
$vars['TEMP'] = $folder
$vars['TMP'] = $folder
[void][IO.Directory]::CreateDirectory($folder)
try {
  [Console]::Error.WriteLine("profile: $folder")
  $why = [ReleaseStart]::Judge($folder)
  if ($why) { "unsafe $why" } else { [ReleaseStart]::Run($Program, $Work, $Log, $Seconds, $vars) }
} finally {
  # A program may have left a child that holds a file: that is no fault of the start.
  try { [ReleaseStart]::Remove((New-Object IO.DirectoryInfo $folder)) }
  catch { [Console]::Error.WriteLine("warning: $folder was not removed: " + ($_.Exception.Message -replace '\s+', ' ')) }
}
