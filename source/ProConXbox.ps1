# ProConXbox.ps1 - Silent Background Switch Pro Controller to Xbox 360 Translator (BetterJoy-compatible Config & HD Rumble)
$BaseDir = if (Test-Path "C:\ProConToXbox") { "C:\ProConToXbox" } else { $PSScriptRoot }
$LogDir = Join-Path $BaseDir "Logs"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir "service.log"

function Write-Log($msg) {
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$ts] $msg" -ErrorAction SilentlyContinue
}

# Load settings from Config.xml (BetterJoy-style appSettings)
$ConfigPath = Join-Path $BaseDir "Config.xml"
$LowFreq = 160
$HighFreq = 320
$EnableRumble = $true
$SwapAB = $false
$SwapXY = $false
$DeadzoneL = 200
$DeadzoneR = 200
$HomeLEDOn = $true

if (Test-Path $ConfigPath) {
    try {
        [xml]$xml = Get-Content $ConfigPath
        $settings = @{}
        foreach ($node in $xml.configuration.appSettings.add) {
            $settings[$node.key] = $node.value
        }
        if ($settings.ContainsKey("LowFreqRumble"))  { $LowFreq = [double]$settings["LowFreqRumble"] }
        if ($settings.ContainsKey("HighFreqRumble")) { $HighFreq = [double]$settings["HighFreqRumble"] }
        if ($settings.ContainsKey("EnableRumble"))   { $EnableRumble = ($settings["EnableRumble"] -eq "true") }
        if ($settings.ContainsKey("SwapAB"))         { $SwapAB = ($settings["SwapAB"] -eq "true") }
        if ($settings.ContainsKey("SwapXY"))         { $SwapXY = ($settings["SwapXY"] -eq "true") }
        if ($settings.ContainsKey("deadzone"))       { $DeadzoneL = [int]$settings["deadzone"] }
        if ($settings.ContainsKey("deadzone2"))      { $DeadzoneR = [int]$settings["deadzone2"] }
        if ($settings.ContainsKey("HomeLEDOn"))      { $HomeLEDOn = ($settings["HomeLEDOn"] -eq "true") }
        Write-Log "Loaded Config.xml (LowFreq=$LowFreq Hz, HighFreq=$HighFreq Hz, Rumble=$EnableRumble, SwapAB=$SwapAB, SwapXY=$SwapXY, DZ=$DeadzoneL/$DeadzoneR, HomeLED=$HomeLEDOn)"
    } catch {
        Write-Log "Warning: Failed to parse Config.xml, using built-in defaults."
    }
}

$DllPath = Join-Path $BaseDir "Nefarius.ViGEm.Client.dll"
if (-not (Test-Path $DllPath)) {
    $DllPath = "$PSScriptRoot\Nefarius.ViGEm.Client.dll"
}

if (-not (Test-Path $DllPath)) {
    Write-Log "Downloading Nefarius.ViGEm.Client.dll..."
    $Nupkg = "$env:TEMP\vigem.zip"
    Invoke-WebRequest "https://www.nuget.org/api/v2/package/Nefarius.ViGEm.Client/1.21.256" -OutFile $Nupkg
    Expand-Archive $Nupkg -DestinationPath "$env:TEMP\vigem" -Force
    Copy-Item "$env:TEMP\vigem\lib\netstandard2.0\Nefarius.ViGEm.Client.dll" $DllPath
}

Add-Type -Path $DllPath

$TranslatorCode = @"
using System;
using System.IO;
using System.Threading;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using Nefarius.ViGEm.Client;
using Nefarius.ViGEm.Client.Targets;
using Nefarius.ViGEm.Client.Targets.Xbox360;

public class ProConService {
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

    static string _logPath;
    static double _lowFreqHz = 160.0;
    static double _highFreqHz = 320.0;
    static bool _enableRumble = true;
    static bool _swapAB = false;
    static bool _swapXY = false;
    static int _dzL = 200;
    static int _dzR = 200;
    static bool _homeLedOn = true;

    static void Log(string msg) {
        if (string.IsNullOrEmpty(_logPath)) return;
        try {
            File.AppendAllText(_logPath, "[" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "] " + msg + Environment.NewLine);
        } catch { }
    }

    static string FindController() {
        Guid g; HidD_GetHidGuid(out g);
        IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
        SP_DEVICE_INTERFACE_DATA data = new SP_DEVICE_INTERFACE_DATA { cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVICE_INTERFACE_DATA)) };
        uint idx = 0;
        while (SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, idx++, ref data)) {
            uint req = 0;
            SetupDiGetDeviceInterfaceDetail(set, ref data, IntPtr.Zero, 0, out req, IntPtr.Zero);
            IntPtr buf = Marshal.AllocHGlobal((int)req);
            Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
            if (SetupDiGetDeviceInterfaceDetail(set, ref data, buf, req, out req, IntPtr.Zero)) {
                string path = Marshal.PtrToStringAuto(IntPtr.Add(buf, 4));
                if (path.IndexOf("057e", StringComparison.OrdinalIgnoreCase) >= 0 && path.IndexOf("2009", StringComparison.OrdinalIgnoreCase) >= 0) {
                    Marshal.FreeHGlobal(buf); SetupDiDestroyDeviceInfoList(set); return path;
                }
            }
            Marshal.FreeHGlobal(buf);
        }
        SetupDiDestroyDeviceInfoList(set);
        return null;
    }

    static short Scale12BitToShort(int val12, int deadzone) {
        int centered = val12 - 2048;
        if (Math.Abs(centered) < deadzone) return 0;
        int scaled = centered * 22;
        if (scaled > 32767) return 32767;
        if (scaled < -32768) return -32768;
        return (short)scaled;
    }

    // Exact Switch logarithmic frequency & non-linear amplitude encoder (matches BetterJoy / dekuNukem spec)
    static byte EncodeFreq(double freqHz) {
        if (freqHz < 40.875885) freqHz = 40.875885;
        if (freqHz > 1252.572266) freqHz = 1252.572266;
        return (byte)Math.Round(32.0 * Math.Log(freqHz / 10.0, 2.0));
    }

    static byte EncodeAmplitude(double amp01) {
        if (amp01 <= 0.001) return 0;
        if (amp01 > 0.85) amp01 = 0.85; // Safe Bluetooth cap (85% of full LRA stroke)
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
            pkt[offset + 0] = 0x00;
            pkt[offset + 1] = 0x01;
            pkt[offset + 2] = 0x40;
            pkt[offset + 3] = 0x40;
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

    static byte[] BuildRumblePacket(int reportLen, byte counter, byte largeMotor, byte smallMotor) {
        byte[] pkt = new byte[Math.Max(reportLen, 10)];
        pkt[0] = 0x10;
        pkt[1] = (byte)(counter & 0x0F);

        double lfAmp = largeMotor / 255.0;
        double hfAmp = smallMotor / 255.0;

        // Pack identical left & right LRA channels using BetterJoy's HighFreqRumble & LowFreqRumble
        PackHalfRumble(pkt, 2, _highFreqHz, hfAmp, _lowFreqHz, lfAmp);
        PackHalfRumble(pkt, 6, _highFreqHz, hfAmp, _lowFreqHz, lfAmp);
        return pkt;
    }

    static void SendSubcommand(FileStream fs, int outLen, ref byte counter, byte subId, byte[] args) {
        try {
            byte[] pkt = new byte[Math.Max(outLen, 12 + args.Length)];
            pkt[0] = 0x01;
            pkt[1] = (byte)(counter++ & 0x0F);
            pkt[2] = 0x00; pkt[3] = 0x01; pkt[4] = 0x40; pkt[5] = 0x40;
            pkt[6] = 0x00; pkt[7] = 0x01; pkt[8] = 0x40; pkt[9] = 0x40;
            pkt[10] = subId;
            Array.Copy(args, 0, pkt, 11, args.Length);
            fs.Write(pkt, 0, pkt.Length);
            fs.Flush();
            Thread.Sleep(25);
        } catch { }
    }

    public static void RunLoop(string logPath, double lowFreq, double highFreq, bool enableRumble, bool swapAB, bool swapXY, int dzL, int dzR, bool homeLed) {
        _logPath = logPath;
        _lowFreqHz = lowFreq;
        _highFreqHz = highFreq;
        _enableRumble = enableRumble;
        _swapAB = swapAB;
        _swapXY = swapXY;
        _dzL = dzL;
        _dzR = dzR;
        _homeLedOn = homeLed;

        var client = new ViGEmClient();
        Log("ViGEmClient initialized. Polling for Pro Controller...");

        while (true) {
            string path = FindController();
            if (path == null) { Thread.Sleep(2000); continue; }

            try {
                using (var handle = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
                    if (handle.IsInvalid) { Thread.Sleep(2000); continue; }
                    IntPtr pp; HidD_GetPreparsedData(handle, out pp);
                    HIDP_CAPS caps; HidP_GetCaps(pp, out caps); HidD_FreePreparsedData(pp);

                    int inLen = caps.InputReportByteLength;
                    int outLen = caps.OutputReportByteLength;

                    var xbox = client.CreateXbox360Controller();

                    object rumbleLock = new object();
                    byte pendingLarge = 0, pendingSmall = 0;
                    byte lastSentLarge = 255, lastSentSmall = 255;
                    byte packetCounter = 0;
                    int consecutiveWriteErrors = 0;
                    bool rumbleActive = (_enableRumble && outLen >= 10);
                    Stopwatch rumbleTimer = Stopwatch.StartNew();

                    xbox.FeedbackReceived += (sender, e) => {
                        lock (rumbleLock) {
                            pendingLarge = e.LargeMotor < 12 ? (byte)0 : e.LargeMotor;
                            pendingSmall = e.SmallMotor < 12 ? (byte)0 : e.SmallMotor;
                        }
                    };

                    xbox.Connect();

                    using (var fs = new FileStream(handle, FileAccess.ReadWrite, Math.Max(inLen, outLen), false)) {
                        // BetterJoy initialization sequence:
                        // 1. Subcommand 0x48: Enable Vibration
                        if (rumbleActive) {
                            SendSubcommand(fs, outLen, ref packetCounter, 0x48, new byte[] { 0x01 });
                        }
                        // 2. Subcommand 0x30: Set Player 1 LED solid
                        SendSubcommand(fs, outLen, ref packetCounter, 0x30, new byte[] { 0x01 });
                        // 3. Subcommand 0x38: Set HOME LED ring solid on (if HomeLEDOn=true)
                        if (_homeLedOn) {
                            SendSubcommand(fs, outLen, ref packetCounter, 0x38, new byte[] { 0x01, 0xF0, 0xF0 });
                        }

                        Log("Pro Controller connected! Virtual Xbox 360 pad active (InLen=" + inLen + ", OutLen=" + outLen + ").");

                        byte[] buf = new byte[inLen];
                        while (fs.Read(buf, 0, buf.Length) >= 12) {
                            if (rumbleActive && rumbleTimer.ElapsedMilliseconds >= 40) {
                                byte curLarge, curSmall;
                                lock (rumbleLock) {
                                    curLarge = pendingLarge;
                                    curSmall = pendingSmall;
                                }

                                bool isStop = (curLarge == 0 && curSmall == 0) && (lastSentLarge != 0 || lastSentSmall != 0);
                                bool isChange = Math.Abs(curLarge - lastSentLarge) >= 10 || Math.Abs(curSmall - lastSentSmall) >= 10;

                                if (isStop || isChange) {
                                    try {
                                        byte[] outPkt = BuildRumblePacket(outLen, packetCounter++, curLarge, curSmall);
                                        fs.Write(outPkt, 0, outPkt.Length);
                                        fs.Flush();
                                        lastSentLarge = curLarge;
                                        lastSentSmall = curSmall;
                                        consecutiveWriteErrors = 0;
                                    } catch (Exception ex) {
                                        consecutiveWriteErrors++;
                                        if (consecutiveWriteErrors >= 3) {
                                            rumbleActive = false;
                                            Log("Rumble circuit-breaker tripped after 3 write errors: " + ex.Message);
                                        }
                                    }
                                }
                                rumbleTimer.Restart();
                            }

                            byte id = buf[0];
                            if (id == 0x30) {
                                byte b3 = buf[3], b4 = buf[4], b5 = buf[5];
                                bool swY = (b3 & 0x01) != 0;
                                bool swX = (b3 & 0x02) != 0;
                                bool swB = (b3 & 0x04) != 0;
                                bool swA = (b3 & 0x08) != 0;

                                xbox.SetButtonState(Xbox360Button.A, _swapAB ? swA : swB);
                                xbox.SetButtonState(Xbox360Button.B, _swapAB ? swB : swA);
                                xbox.SetButtonState(Xbox360Button.X, _swapXY ? swX : swY);
                                xbox.SetButtonState(Xbox360Button.Y, _swapXY ? swY : swX);

                                xbox.SetButtonState(Xbox360Button.RightShoulder, (b3 & 0x40) != 0);
                                xbox.SetSliderValue(Xbox360Slider.RightTrigger, (byte)((b3 & 0x80) != 0 ? 255 : 0));

                                xbox.SetButtonState(Xbox360Button.Back, (b4 & 0x01) != 0);
                                xbox.SetButtonState(Xbox360Button.Start, (b4 & 0x02) != 0);
                                xbox.SetButtonState(Xbox360Button.RightThumb, (b4 & 0x04) != 0);
                                xbox.SetButtonState(Xbox360Button.LeftThumb, (b4 & 0x08) != 0);
                                xbox.SetButtonState(Xbox360Button.Guide, (b4 & 0x10) != 0);

                                xbox.SetButtonState(Xbox360Button.Down, (b5 & 0x01) != 0);
                                xbox.SetButtonState(Xbox360Button.Up, (b5 & 0x02) != 0);
                                xbox.SetButtonState(Xbox360Button.Right, (b5 & 0x04) != 0);
                                xbox.SetButtonState(Xbox360Button.Left, (b5 & 0x08) != 0);
                                xbox.SetButtonState(Xbox360Button.LeftShoulder, (b5 & 0x40) != 0);
                                xbox.SetSliderValue(Xbox360Slider.LeftTrigger, (byte)((b5 & 0x80) != 0 ? 255 : 0));

                                int lx = buf[6] | ((buf[7] & 0x0F) << 8);
                                int ly = (buf[7] >> 4) | (buf[8] << 4);
                                int rx = buf[9] | ((buf[10] & 0x0F) << 8);
                                int ry = (buf[10] >> 4) | (buf[11] << 4);

                                xbox.SetAxisValue(Xbox360Axis.LeftThumbX, Scale12BitToShort(lx, _dzL));
                                xbox.SetAxisValue(Xbox360Axis.LeftThumbY, Scale12BitToShort(ly, _dzL));
                                xbox.SetAxisValue(Xbox360Axis.RightThumbX, Scale12BitToShort(rx, _dzR));
                                xbox.SetAxisValue(Xbox360Axis.RightThumbY, Scale12BitToShort(ry, _dzR));
                                xbox.SubmitReport();
                            }
                            else if (id == 0x3F) {
                                byte b1 = buf[1], b2 = buf[2], d = buf[3];
                                bool swB = (b1 & 0x01) != 0;
                                bool swA = (b1 & 0x02) != 0;
                                bool swY = (b1 & 0x04) != 0;
                                bool swX = (b1 & 0x08) != 0;

                                xbox.SetButtonState(Xbox360Button.A, _swapAB ? swA : swB);
                                xbox.SetButtonState(Xbox360Button.B, _swapAB ? swB : swA);
                                xbox.SetButtonState(Xbox360Button.X, _swapXY ? swX : swY);
                                xbox.SetButtonState(Xbox360Button.Y, _swapXY ? swY : swX);

                                xbox.SetButtonState(Xbox360Button.LeftShoulder, (b1 & 0x10) != 0);
                                xbox.SetButtonState(Xbox360Button.RightShoulder, (b1 & 0x20) != 0);
                                xbox.SetSliderValue(Xbox360Slider.LeftTrigger, (byte)((b1 & 0x40) != 0 ? 255 : 0));
                                xbox.SetSliderValue(Xbox360Slider.RightTrigger, (byte)((b1 & 0x80) != 0 ? 255 : 0));

                                xbox.SetButtonState(Xbox360Button.Back, (b2 & 0x01) != 0);
                                xbox.SetButtonState(Xbox360Button.Start, (b2 & 0x02) != 0);
                                xbox.SetButtonState(Xbox360Button.LeftThumb, (b2 & 0x04) != 0);
                                xbox.SetButtonState(Xbox360Button.RightThumb, (b2 & 0x08) != 0);
                                xbox.SetButtonState(Xbox360Button.Guide, (b2 & 0x10) != 0);

                                xbox.SetButtonState(Xbox360Button.Up, d == 0 || d == 1 || d == 7);
                                xbox.SetButtonState(Xbox360Button.Right, d == 1 || d == 2 || d == 3);
                                xbox.SetButtonState(Xbox360Button.Down, d == 3 || d == 4 || d == 5);
                                xbox.SetButtonState(Xbox360Button.Left, d == 5 || d == 6 || d == 7);

                                xbox.SetAxisValue(Xbox360Axis.LeftThumbX, (short)(BitConverter.ToUInt16(buf, 4) - 32768));
                                xbox.SetAxisValue(Xbox360Axis.LeftThumbY, (short)(32767 - BitConverter.ToUInt16(buf, 6)));
                                xbox.SetAxisValue(Xbox360Axis.RightThumbX, (short)(BitConverter.ToUInt16(buf, 8) - 32768));
                                xbox.SetAxisValue(Xbox360Axis.RightThumbY, (short)(32767 - BitConverter.ToUInt16(buf, 10)));
                                xbox.SubmitReport();
                            }
                        }
                    }
                    xbox.Disconnect();
                    Log("Pro Controller disconnected or went to sleep.");
                }
            } catch (Exception ex) {
                Log("Connection loop exception: " + ex.Message);
                Thread.Sleep(2000);
            }
        }
    }
}
"@

Add-Type -TypeDefinition $TranslatorCode -ReferencedAssemblies @($DllPath, "netstandard")
[ProConService]::RunLoop($LogFile, $LowFreq, $HighFreq, $EnableRumble, $SwapAB, $SwapXY, $DeadzoneL, $DeadzoneR, $HomeLEDOn)
