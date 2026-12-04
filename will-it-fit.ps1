<#
will-it-fit.ps1 - will a Qwen3.6-35B-A3B MTP GGUF fit on this PC's integrated GPU (Windows, llama.cpp Vulkan)?
Reads two numbers from Windows, does the sum from the "Will it fit?" sheet, changes nothing.

  powershell -NoProfile -ExecutionPolicy Bypass -File .\will-it-fit.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File .\will-it-fit.ps1 -Context 65536 -NoDraft

Room  = (dedicated + half of visible RAM) x 0.95 - graphics memory already in use
Needs = file + 0.75 GiB + 0.025 GiB per 1K context   (MTP draft head on; about 0.7 less with it off)
Measured on one Radeon 890M / 32 GB machine. Anything within 0.5 GiB of the line is a coin flip, because what the desktop holds moves by that much.
#>
param(
    [int]$Context = 32768,
    [switch]$NoDraft
)
$ErrorActionPreference = 'Stop'

$visible = (Get-CimInstance Win32_OperatingSystem).TotalVisibleMemorySize / 1MB   # KiB -> GiB

# Dedicated memory: the registry's 64-bit value. Win32_VideoController.AdapterRAM is 32-bit and lies above 4 GB.
$dedicated = 0.0
$class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
foreach ($k in Get-ChildItem $class -ErrorAction SilentlyContinue) {
    $v = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).'HardwareInformation.qwMemorySize'
    if ($v -and ($v / 1GB) -gt $dedicated) { $dedicated = $v / 1GB }
}

# Graphics memory other programs hold right now (both pools, all adapters).
$inUse = 0.0
try {
    $s = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage', '\GPU Adapter Memory(*)\Shared Usage').CounterSamples
    $inUse = ($s | Measure-Object CookedValue -Sum).Sum / 1GB
} catch { Write-Warning "Couldn't read GPU memory counters; assuming nothing else is on the GPU." }

$room = ($dedicated + $visible / 2) * 0.95 - $inUse
$work = 0.75 + 0.025 * ($Context / 1024)
if ($NoDraft) { $work -= 0.7 }

"Windows sees      {0,6:N2} GiB of RAM" -f $visible
"Dedicated (BIOS)  {0,6:N2} GiB" -f $dedicated
"Already in use    {0,6:N2} GiB" -f $inUse
"Room for a model  {0,6:N2} GiB" -f $room
"Context {0}, draft head {1}: needs file + {2:N2} GiB" -f $Context, $(if ($NoDraft) { 'off' } else { 'on' }), $work
""
$files = [ordered]@{ 'UD-Q2_K_XL' = 11.71; 'UD-Q3_K_M' = 15.93; 'UD-IQ4_XS' = 16.96; 'UD-Q4_K_S' = 19.92; 'UD-Q4_K_M' = 21.11 }
"{0,-12} {1,7} {2,7} {3,8}  {4}" -f 'File', 'GiB', 'Needs', 'Margin', 'Verdict'
foreach ($f in $files.GetEnumerator()) {
    $need = $f.Value + $work
    $m = $room - $need
    $verdict = if ($m -ge 0.5) { 'fits' } elseif ($m -ge -0.5) { 'too close to call' } else { 'will not load' }
    "{0,-12} {1,7:N2} {2,7:N2} {3,8:N2}  {4}" -f $f.Key, $f.Value, $need, $m, $verdict
}
""
if ($dedicated -gt 0 -and $visible -lt 16) {
    "Note: whatever lands in the shared pool comes out of the {0:N1} GiB Windows has. Close browsers before loading the big files." -f $visible
}
