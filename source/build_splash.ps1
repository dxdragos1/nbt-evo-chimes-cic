# Builds splash (the install screen) the same way as volume.
# splash.c (+font.h) is compiled for SH4 on Compiler Explorer (GCC 14.2, sh-unknown-elf) three times with the same layout
# (VIEW 1: first functions, 2: the others, 3: strings and data), because it shows at most 5000 lines of disassembly.
# The font (font.bin, made by FontGen.cs) are placed by this script at ART_BASE. Everything goes at the end of the base binary's
# data segment and calls the CIC's libraries through that binary's own PLT. Usage: build_splash.ps1 -Base volume.base -Out splash
param([string]$Base, [string]$Out)
$ErrorActionPreference = 'Stop'
$g = $PSScriptRoot
$old = $Base
$b = [IO.File]::ReadAllBytes($old)
function u32($o) { [BitConverter]::ToUInt32($b, $o) }
if ((u32 (52 + 3 * 32)) -ne 1 -or (u32 (52 + 3 * 32 + 4)) -ne 0x4548 -or (u32 (52 + 3 * 32 + 8)) -ne 0x08045548 -or (u32 (52 + 3 * 32 + 16)) -ne 0x180) { throw 'not the base volume binary' }
$base = 0x080456c8; $fileAt = 0x46c8; $artBase = 0x08050000
$art = [IO.File]::ReadAllBytes("$g\font.bin")
$bssBase = ($artBase + $art.Length + 0xfff) -band 0xfffff000 # memory for the variables right after the pictures
$syms = @{}
for ($i = 0; $i -lt 48; $i++) {
  $o = 0x824 + 12 * $i; $sym = (u32 ($o + 4)) -shr 8
  $so = 0x578 + (u32 (0x268 + 16 * $sym)); $e = $so; while ($b[$e]) { $e++ }
  $syms[[Text.Encoding]::ASCII.GetString($b, $so, $e - $so)] = 0x08040a64 + 28 + 28 * $i
}
$ld = (($syms.Keys | Sort-Object | % { "_{0} = 0x{1:x};" -f $_, $syms[$_] }) -join "`n") + "`n" + [IO.File]::ReadAllText("$g\font.ld")
$ld += @"
SECTIONS {
 . = 0x$('{0:x}' -f $base);
 .p1 : { *(.p0) *(.p1) }
 .p2 : { *(.p2) }
 .p3 : { *(.p3) }
 .tx : { *(.text*) }
 .rodata : { *(.rodata*) *(.data*) *(.sdata*) . = ALIGN(4); *(.zz) . = ALIGN(4); _blob_end = .; }
 . = 0x$('{0:x}' -f $bssBase);
 .bss : { *(.bss*) *(.sbss*) *(COMMON) . = ALIGN(4); _bss_end = .; }
 /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
"@
$bytes = @{}; $maps = @(); $lists = @(); $script:dis = @(); $script:pad = 0
foreach ($view in 1, 2, 3, 4) {
  $req = @{
    source = [IO.File]::ReadAllText("$g\splash.c")
    options = @{ userArguments = "-DVIEW=$view -m4 -ml -O2 -fno-pic -fno-pie -fno-builtin -fno-tree-loop-distribute-patterns -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables -fno-exceptions -Wall -nostdlib -static -Wl,-T,link.ld -Wl,-e,__start -Wl,--no-warn-rwx-segments -Wl,--print-map"
      filters = @{ binary = $true; labels = $false; directives = $false; commentOnly = $false; demangle = $false; intel = $false; libraryCode = $false; execute = $false; trim = $false }
      compilerOptions = @{}; tools = @(); libraries = @() }
    files = @(@{ filename = 'link.ld'; contents = $ld }, @{ filename = 'font.h'; contents = [IO.File]::ReadAllText("$g\font.h") })
    lang = 'c'; allowStoreCodeDebug = $false
  } | ConvertTo-Json -Depth 8
  $r = Invoke-RestMethod -Method Post 'https://godbolt.org/api/compiler/cshg1420/compile' -ContentType 'application/json' -Headers @{ Accept = 'application/json' } -Body $req
  $err = ($r.stderr | % text) -join "`n"
  if ($r.code -ne 0) { $err; throw "compile failed (view $view)" }
  $warn = ($err -split "`n" | ? { $_ -match 'warning|error' -and $_ -notmatch 'section .* changed|ignoring changed section|dwarf line number' }) -join "`n"
  if ($warn) { "--- view $view says:"; $warn }
  $map = (($r.stdout | % text) -join "`n")
  $maps += ,(($map -split "`n" | ? { $_ -match '^\s*(0x[0-9a-f]+|\.\w+\s+0x)' -and $_ -notmatch 'debug|^\s*0x0+\s' } | % { $_ -replace '/tmp/\w+\.o', 'obj' }) -join "`n")
  $txt = ($r.asm | % text) -join "`n"
  if ($txt -match 'truncated') { throw "view $view truncated" }
  $lists += ($r.asm | % { "{0:x} {1} {2}" -f $_.address, ($_.opcodes -join ''), $_.text })
  foreach ($l in $r.asm) {
    if (-not $l.address) { continue }
    $a = [uint32]$l.address; $k = 0
    foreach ($h in $l.opcodes) { $v = [Convert]::ToByte($h, 16); if ($bytes.ContainsKey($a + $k) -and $bytes[$a + $k] -ne $v) { if ($bytes[$a + $k] -eq 0 -or $v -eq 0) { $script:pad++; if ($v -eq 0) { $v = $bytes[$a + $k] } } else { $script:dis += ("view $view disagrees at {0:x}" -f ($a + $k)) } }; $bytes[$a + $k] = $v; $k++ }
  }
  "view {0}: {1} lines" -f $view, $r.asm.Count
}
$script:dis | select -First 5; if ($script:dis.Count) { $maps | % { "=== map"; $_ } | Set-Content "$g\maps.txt"; $lists | Set-Content "$g\listing.txt"; throw "views disagree: $($script:dis.Count) bytes" }
if ($maps[0] -ne $maps[1] -or $maps[1] -ne $maps[2] -or $maps[2] -ne $maps[3]) { $maps | % { "=== map"; $_ } | Set-Content "$g\maps.txt"; throw 'the three layouts differ (maps.txt)' }
$maps[0] | Set-Content -Encoding ascii "$g\map.txt"
$lists | Set-Content -Encoding ascii "$g\listing.txt"
# where things are, from the map
function mapsym($n) { if ($maps[0] -match "0x([0-9a-f]+)\s+$n\b") { [Convert]::ToUInt32($matches[1], 16) } else { throw "no $n in the map" } }
$blobEnd = mapsym '_blob_end'; $bssEnd = mapsym '_bss_end'
if ($blobEnd -gt $artBase) { throw 'code runs into the pictures' }
"code+strings+data {0:x}..{1:x} ({2} bytes), pictures {3:x} ({4} bytes), memory to {5:x}" -f $base, $blobEnd, ($blobEnd - $base), $artBase, $art.Length, $bssEnd
"padding bytes shown as 0 in one view and nop in another: $script:pad"
# start code (.p0, 0x54 bytes) is not shown by Compiler Explorer: it is the base binary's own _start, same alignment, with our main
$main = mapsym '_main'; if ((mapsym '__start') -ne $base) { throw '__start is not first' }
for ($i = 0; $i -lt 0x54; $i++) { $bytes[[uint32]($base + $i)] = $b[0x255c + $i] }
$mb = [BitConverter]::GetBytes([uint32]$main); for ($i = 0; $i -lt 4; $i++) { $bytes[[uint32]($base + 0x4c + $i)] = $mb[$i] }
"main at {0:x}" -f $main
# every byte up to _blob_end must have been shown once (objdump writes ... for runs of zeros: those stay 0)
$missing = 0; for ($a = $base; $a -lt $blobEnd; $a++) { if (-not $bytes.ContainsKey([uint32]$a)) { $missing++ } }
"bytes not shown (zero runs): $missing"
$end = $artBase + $art.Length
$n = New-Object byte[] ($fileAt + ($end - $base))
[Array]::Copy($b, $n, $fileAt)
# the base binary's own code and strings (.text + .rodata, 0xfc0..0x4548) are never used: our start code calls only
# the PLT and our main. Cleared, so only the ELF plumbing (headers, dynamic, PLT, GOT) of that binary remains.
[Array]::Clear($n, 0xfc0, 0x4548 - 0xfc0)
foreach ($k in $bytes.Keys) { if ($k -ge $base -and $k -lt $blobEnd) { $n[$fileAt + ($k - $base)] = $bytes[$k] } elseif ($k -lt 0x08045548 -or $k -ge $end) { } else { throw ("byte outside our area at {0:x}" -f $k) } }
[Array]::Copy($art, 0, $n, $fileAt + ($artBase - $base), $art.Length)
function p32($o, $v) { $x = [BitConverter]::GetBytes([uint32]$v); [Array]::Copy($x, 0, $n, $o, 4) }
p32 24 $base
p32 32 0; [BitConverter]::GetBytes([uint16]0).CopyTo($n, 48); [BitConverter]::GetBytes([uint16]0).CopyTo($n, 50)
$ph = 52 + 3 * 32
p32 ($ph + 16) ($end - 0x08045548)
p32 ($ph + 20) ($bssEnd - 0x08045548)
p32 ($ph + 24) 7
[IO.File]::WriteAllBytes($Out, $n)
"wrote $Out, $($n.Length) bytes"

