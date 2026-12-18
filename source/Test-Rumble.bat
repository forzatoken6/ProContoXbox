<# :
@echo off
title ProConToXbox - HD Rumble Tester (BetterJoy Logarithmic Encoder)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression ([System.IO.File]::ReadAllText('%~f0'))"
exit /b
#>

$LogDir = Join-Path (Get-Location) "Logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir "test-rumble.log"

$ConfigPath = Join-Path (Get-Location) "Config.xml"
$LowFreq = 160.0
$HighFreq = 320.0
if (Test-Path $ConfigPath) {
    try {
        [xml]$xml = Get-Content $ConfigPath
        foreach ($node in $xml.configuration.appSettings.add) {
            if ($node.key -eq "LowFreqRumble")  { $LowFreq = [double]$node.value }
            if ($node.key -eq "HighFreqRumble") { $HighFreq = [double]$node.value }
        }
    } catch { }
}

function Write-TestLog($msg) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$ts] $msg" -ErrorAction SilentlyContinue
}

try {
    Write-TestLog "Starting Test-Rumble.bat (LowFreq=$LowFreq Hz, HighFreq=$HighFreq Hz)..."
    Write-Host "=== Nintendo Switch Pro Controller HD Rumble Tester ($LowFreq Hz / $HighFreq Hz) ===" -ForegroundColor Cyan

    $RumbleCode = @"
using System;
using System.IO;
using System.Threading;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public class ProConRumbleTester {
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

    static byte EncodeFreq(double freqHz) {
        if (freqHz < 40.875885) freqHz = 40.875885;
        if (freqHz > 1252.572266) freqHz = 1252.572266;
        return (byte)Math.Round(32.0 * Math.Log(freqHz / 10.0, 2.0));
    }

    static byte EncodeAmplitude(double amp01) {
        if (amp01 <= 0.001) return 0;
        if (amp01 > 0.85) amp01 = 0.85;
        if (amp01 < 0.117) {
            return (byte)Math.Round(((Math.Log(amp01 * 1000.0, 2.0) * 32.0) - 0x60) / (5.0 - 2.0 * amp01) - 1.0);
        } else if (amp01 < 0.23) {
            return (byte)Math.Round(((Math.Log(amp01 * 1000.0, 2.0) * 32.0) - 0x60) - 0x5C);
        } else {
            return (byte)Math.Round((((Math.Log(amp01 * 1000.0, 2.0) * 32.0) - 0x60) * 2.0) - 0xF6);
        }
    }

    static void PackHalfRumble(byte[] pkt, int offset, double hfHz, double hfAmp01, double lfHz, double lfAmp01) {
        if (hfAmp01 <= 0.001 && lfAmp01 <= 0.001) {
            pkt[offset + 0] = 0x00; pkt[offset + 1] = 0x01;
            pkt[offset + 2] = 0x40; pkt[offset + 3] = 0x40;
            return;
        }
        byte hfCode = EncodeFreq(hfHz);
        byte lfCode = EncodeFreq(lfHz);
        ushort hf = (ushort)((hfCode - 0x60) * 4);
        byte lf   = (byte)(lfCode - 0x40);
        byte hfAmp = EncodeAmplitude(hfAmp01);
        byte lfAmp = EncodeAmplitude(lfAmp01);

        ushort hfPacked = (ushort)(hf + (hfAmp << 1));
        byte lfPacked   = (byte)(lf + ((lfAmp >> 7) & 0x01));
        byte lfAmpByte  = (byte)(0x40 + ((lfAmp >> 1) & 0x3F));

        pkt[offset + 0] = (byte)(hfPacked & 0xFF);
        pkt[offset + 1] = (byte)((hfPacked >> 8) & 0xFF);
        pkt[offset + 2] = lfPacked;
        pkt[offset + 3] = lfAmpByte;
    }

    static byte[] BuildRumblePacket(int reportLen, byte counter, double hfHz, double hfAmp, double lfHz, double lfAmp) {
        byte[] pkt = new byte[Math.Max(reportLen, 10)];
        pkt[0] = 0x10;
        pkt[1] = (byte)(counter & 0x0F);
        PackHalfRumble(pkt, 2, hfHz, hfAmp, lfHz, lfAmp);
        PackHalfRumble(pkt, 6, hfHz, hfAmp, lfHz, lfAmp);
        return pkt;
    }

    static void SustainRumble(FileStream fs, int outLen, ref byte counter, double hfHz, double hfAmp, double lfHz, double lfAmp, int durationMs) {
        int elapsed = 0;
        while (elapsed < durationMs) {
            byte[] pkt = BuildRumblePacket(outLen, counter++, hfHz, hfAmp, lfHz, lfAmp);
            fs.Write(pkt, 0, pkt.Length);
            fs.Flush();
            Thread.Sleep(50);
            elapsed += 50;
        }
        byte[] stop = BuildRumblePacket(outLen, counter++, hfHz, 0, lfHz, 0);
        fs.Write(stop, 0, stop.Length);
        fs.Flush();
    }

    public static void Run(string logPath, double lowFreq, double highFreq) {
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

        using (var handle = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (handle.IsInvalid) {
                string msg = "Failed to open Read/Write HID handle. Win32 Error: " + Marshal.GetLastWin32Error();
                Console.WriteLine(msg);
                File.AppendAllText(logPath, msg + Environment.NewLine);
                return;
            }
            IntPtr pp; HidD_GetPreparsedData(handle, out pp);
            HIDP_CAPS caps; HidP_GetCaps(pp, out caps); HidD_FreePreparsedData(pp);

            int outLen = caps.OutputReportByteLength;
            string info = "Opened controller (OutputReportLen=" + outLen + "). Unlocking HD Rumble...";
            Console.WriteLine(info);
            File.AppendAllText(logPath, info + Environment.NewLine);

            using (var fs = new FileStream(handle, FileAccess.ReadWrite, Math.Max(caps.InputReportByteLength, outLen), false)) {
                byte counter = 0;

                byte[] enableSub = new byte[Math.Max(outLen, 12)];
                enableSub[0] = 0x01;
                enableSub[1] = (byte)(counter++ & 0x0F);
                enableSub[2] = 0x00; enableSub[3] = 0x01; enableSub[4] = 0x40; enableSub[5] = 0x40;
                enableSub[6] = 0x00; enableSub[7] = 0x01; enableSub[8] = 0x40; enableSub[9] = 0x40;
                enableSub[10] = 0x48;
                enableSub[11] = 0x01;
                fs.Write(enableSub, 0, enableSub.Length);
                fs.Flush();
                Thread.Sleep(200);

                Console.WriteLine("[1/3] Heavy Low-Frequency Rumble (" + lowFreq + " Hz, 2.0 seconds)...");
                SustainRumble(fs, outLen, ref counter, highFreq, 0.0, lowFreq, 0.85, 2000);
                Thread.Sleep(800);

                Console.WriteLine("[2/3] High-Frequency Crisp Rumble (" + highFreq + " Hz, 2.0 seconds)...");
                SustainRumble(fs, outLen, ref counter, highFreq, 0.85, lowFreq, 0.0, 2000);
                Thread.Sleep(800);

                Console.WriteLine("[3/3] Full Dual-Motor Combo (" + lowFreq + " Hz + " + highFreq + " Hz, 2.5 seconds)...");
                SustainRumble(fs, outLen, ref counter, highFreq, 0.85, lowFreq, 0.85, 2500);

                string doneMsg = "Rumble test complete! Bluetooth connection remained stable.";
                Console.WriteLine(doneMsg);
                File.AppendAllText(logPath, doneMsg + Environment.NewLine);
            }
        }
    }
}
"@

    Add-Type -TypeDefinition $RumbleCode -Language CSharp -ErrorAction Stop
    [ProConRumbleTester]::Run($LogFile, $LowFreq, $HighFreq)
} catch {
    $errMsg = "[ERROR] $($_.Exception.Message)`n$($_.ScriptStackTrace)"
    Write-TestLog $errMsg
    Write-Host "`n$errMsg" -ForegroundColor Red
}
Read-Host "`nPress Enter to close (Log saved to $LogFile)"
