<# :
@echo off
title ProConToXbox - Live Input Tester
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression ([System.IO.File]::ReadAllText('%~f0'))"
exit /b
#>

$LogDir = Join-Path (Get-Location) "Logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir "test-input.log"

function Write-TestLog($msg) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$ts] $msg" -ErrorAction SilentlyContinue
}

try {
    Write-TestLog "Starting Test-Input.bat..."
    Write-Host "=== Nintendo Switch Pro Controller Live Input Tester ===" -ForegroundColor Cyan

    $TesterCode = @"
using System;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public class ProConInputTester {
    [DllImport("hid.dll", SetLastError = true)] static extern void HidD_GetHidGuid(out Guid g);
    [DllImport("hid.dll", SetLastError = true)] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr p);
    [DllImport("hid.dll", SetLastError = true)] static extern bool HidD_FreePreparsedData(IntPtr p);
    [DllImport("hid.dll", SetLastError = true)] static extern int HidP_GetCaps(IntPtr p, out HIDP_CAPS c);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Auto)] static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr e, IntPtr h, uint f);
    [DllImport("setupapi.dll", SetLastError = true)] static extern bool SetupDiEnumDeviceInterfaces(IntPtr d, IntPtr i, ref Guid g, uint m, ref SP_DEVICE_INTERFACE_DATA s);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Auto)] static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr d, ref SP_DEVICE_INTERFACE_DATA s, IntPtr b, uint sz, out uint r, IntPtr i);
    [DllImport("setupapi.dll", SetLastError = true)] static extern bool SetupDiDestroyDeviceInfoList(IntPtr d);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Auto)] static extern SafeFileHandle CreateFile(string p, uint a, uint s, IntPtr sec, uint c, uint fl, IntPtr t);

    [StructLayout(LayoutKind.Sequential)] struct SP_DEVICE_INTERFACE_DATA { public uint cbSize; public Guid InterfaceClassGuid; public uint Flags; public IntPtr Reserved; }
    [StructLayout(LayoutKind.Sequential)] struct HIDP_CAPS {
        public ushort Usage, UsagePage, InputReportByteLength, OutputReportByteLength, FeatureReportByteLength;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 17)] public ushort[] Reserved;
        public ushort NumberLinkCollectionNodes, NumberInputButtonCaps, NumberInputValueCaps, NumberInputDataIndices;
        public ushort NumberOutputButtonCaps, NumberOutputValueCaps, NumberOutputDataIndices;
        public ushort NumberFeatureButtonCaps, NumberFeatureValueCaps, NumberFeatureDataIndices;
    }

    public static void Run(string logPath) {
        Guid g; HidD_GetHidGuid(out g);
        IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
        SP_DEVICE_INTERFACE_DATA data = new SP_DEVICE_INTERFACE_DATA { cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVICE_INTERFACE_DATA)) };
        uint idx = 0;
        string path = null;
        while (SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, idx++, ref data)) {
            uint req = 0;
            SetupDiGetDeviceInterfaceDetail(set, ref data, IntPtr.Zero, 0, out req, IntPtr.Zero);
            IntPtr buf = Marshal.AllocHGlobal((int)req);
            Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
            if (SetupDiGetDeviceInterfaceDetail(set, ref data, buf, req, out req, IntPtr.Zero)) {
                string p = Marshal.PtrToStringAuto(IntPtr.Add(buf, 4));
                if (p.IndexOf("057e", StringComparison.OrdinalIgnoreCase) >= 0 && p.IndexOf("2009", StringComparison.OrdinalIgnoreCase) >= 0) {
                    path = p; Marshal.FreeHGlobal(buf); break;
                }
            }
            Marshal.FreeHGlobal(buf);
        }
        SetupDiDestroyDeviceInfoList(set);

        if (path == null) {
            string msg = "Controller (VID_057E / PID_2009) not found. Press any button on the controller to wake it up.";
            Console.WriteLine(msg);
            File.AppendAllText(logPath, msg + Environment.NewLine);
            return;
        }

        using (var handle = CreateFile(path, 0x80000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (handle.IsInvalid) {
                string msg = "Failed to open HID handle. Win32 Error: " + Marshal.GetLastWin32Error();
                Console.WriteLine(msg);
                File.AppendAllText(logPath, msg + Environment.NewLine);
                return;
            }
            IntPtr pp; HidD_GetPreparsedData(handle, out pp);
            HIDP_CAPS caps; HidP_GetCaps(pp, out caps); HidD_FreePreparsedData(pp);

            string info = "Connected! InputReportLen=" + caps.InputReportByteLength + " | OutputReportLen=" + caps.OutputReportByteLength;
            Console.WriteLine(info);
            File.AppendAllText(logPath, info + Environment.NewLine);
            Console.WriteLine("Press buttons or move sticks (Press Ctrl+C or close window to stop)...\n");

            using (var fs = new FileStream(handle, FileAccess.Read, caps.InputReportByteLength, false)) {
                byte[] buf = new byte[caps.InputReportByteLength];
                string lastState = "";
                while (fs.Read(buf, 0, buf.Length) >= 12) {
                    byte id = buf[0];
                    List<string> pressed = new List<string>();
                    int lx = 0, ly = 0, rx = 0, ry = 0;

                    if (id == 0x30) {
                        byte b3 = buf[3], b4 = buf[4], b5 = buf[5];
                        if ((b3 & 0x01) != 0) pressed.Add("Y");
                        if ((b3 & 0x02) != 0) pressed.Add("X");
                        if ((b3 & 0x04) != 0) pressed.Add("B");
                        if ((b3 & 0x08) != 0) pressed.Add("A");
                        if ((b3 & 0x40) != 0) pressed.Add("R");
                        if ((b3 & 0x80) != 0) pressed.Add("ZR");
                        if ((b4 & 0x01) != 0) pressed.Add("Minus");
                        if ((b4 & 0x02) != 0) pressed.Add("Plus");
                        if ((b4 & 0x04) != 0) pressed.Add("R-Stick");
                        if ((b4 & 0x08) != 0) pressed.Add("L-Stick");
                        if ((b4 & 0x10) != 0) pressed.Add("Home");
                        if ((b4 & 0x20) != 0) pressed.Add("Capture");
                        if ((b5 & 0x01) != 0) pressed.Add("D-Down");
                        if ((b5 & 0x02) != 0) pressed.Add("D-Up");
                        if ((b5 & 0x04) != 0) pressed.Add("D-Right");
                        if ((b5 & 0x08) != 0) pressed.Add("D-Left");
                        if ((b5 & 0x40) != 0) pressed.Add("L");
                        if ((b5 & 0x80) != 0) pressed.Add("ZL");

                        lx = (buf[6] | ((buf[7] & 0x0F) << 8)) - 2048;
                        ly = ((buf[7] >> 4) | (buf[8] << 4)) - 2048;
                        rx = (buf[9] | ((buf[10] & 0x0F) << 8)) - 2048;
                        ry = ((buf[10] >> 4) | (buf[11] << 4)) - 2048;
                        if (Math.Abs(lx) < 200) lx = 0;
                        if (Math.Abs(ly) < 200) ly = 0;
                        if (Math.Abs(rx) < 200) rx = 0;
                        if (Math.Abs(ry) < 200) ry = 0;
                    } else if (id == 0x3F) {
                        byte b1 = buf[1], b2 = buf[2], d = buf[3];
                        if ((b1 & 0x01) != 0) pressed.Add("B");
                        if ((b1 & 0x02) != 0) pressed.Add("A");
                        if ((b1 & 0x04) != 0) pressed.Add("Y");
                        if ((b1 & 0x08) != 0) pressed.Add("X");
                        if ((b1 & 0x10) != 0) pressed.Add("L");
                        if ((b1 & 0x20) != 0) pressed.Add("R");
                        if ((b1 & 0x40) != 0) pressed.Add("ZL");
                        if ((b1 & 0x80) != 0) pressed.Add("ZR");
                        if ((b2 & 0x01) != 0) pressed.Add("Minus");
                        if ((b2 & 0x02) != 0) pressed.Add("Plus");
                        if ((b2 & 0x04) != 0) pressed.Add("L-Stick");
                        if ((b2 & 0x08) != 0) pressed.Add("R-Stick");
                        if ((b2 & 0x10) != 0) pressed.Add("Home");
                        if ((b2 & 0x20) != 0) pressed.Add("Capture");
                        if (d == 0 || d == 1 || d == 7) pressed.Add("D-Up");
                        if (d == 1 || d == 2 || d == 3) pressed.Add("D-Right");
                        if (d == 3 || d == 4 || d == 5) pressed.Add("D-Down");
                        if (d == 5 || d == 6 || d == 7) pressed.Add("D-Left");

                        lx = BitConverter.ToUInt16(buf, 4) - 32768;
                        ly = BitConverter.ToUInt16(buf, 6) - 32768;
                        rx = BitConverter.ToUInt16(buf, 8) - 32768;
                        ry = BitConverter.ToUInt16(buf, 10) - 32768;
                        if (Math.Abs(lx) < 4000) lx = 0;
                        if (Math.Abs(ly) < 4000) ly = 0;
                        if (Math.Abs(rx) < 4000) rx = 0;
                        if (Math.Abs(ry) < 4000) ry = 0;
                    }

                    string btnText = pressed.Count > 0 ? string.Join("+", pressed) : "None";
                    string state = String.Format("[0x{0:X2}] Buttons: {1,-22} | L-Stick: ({2,6},{3,6}) | R-Stick: ({4,6},{5,6})", id, btnText, lx, ly, rx, ry);
                    if (state != lastState) {
                        Console.WriteLine(state);
                        File.AppendAllText(logPath, state + Environment.NewLine);
                        lastState = state;
                    }
                }
            }
        }
    }
}
"@

    Add-Type -TypeDefinition $TesterCode -Language CSharp -ErrorAction Stop
    [ProConInputTester]::Run($LogFile)
} catch {
    $errMsg = "[ERROR] $($_.Exception.Message)`n$($_.ScriptStackTrace)"
    Write-TestLog $errMsg
    Write-Host "`n$errMsg" -ForegroundColor Red
}
Read-Host "`nPress Enter to close (Log saved to $LogFile)"
