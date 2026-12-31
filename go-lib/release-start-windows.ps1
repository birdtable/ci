# release-start-windows.ps1: starts one program for release-start-windows.sh, which says why and judges the answer.
# Windows PowerShell 5.1, and so C# 5.
#
# The answer is the one line on stdout: "exit 0x<8 hex digits>", all 32 bits of the exit code; "running", when the
# program had not ended after -Seconds, and was then ended; "refused <n>", when Windows would not run it, with its
# error's number. The first 8192 bytes the program printed go to the file -Log, and never to stdout.
param(
  [Parameter(Mandatory = $true)][string]$Program,
  [Parameter(Mandatory = $true)][string]$Work,
  [Parameter(Mandatory = $true)][string]$Folder,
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
using System.Text;
using System.Threading;

public static class ReleaseStart {
  [DllImport("kernel32.dll")]
  static extern uint SetErrorMode(uint mode);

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

$vars = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$vars['PATH'] = $path
$vars['SystemRoot'] = $windows
$vars['USERPROFILE'] = $Folder
$vars['TEMP'] = $Folder
$vars['TMP'] = $Folder
[ReleaseStart]::Run($Program, $Work, $Log, $Seconds, $vars)
