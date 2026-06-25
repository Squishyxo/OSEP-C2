# OSEP Toolkit — Cheatsheet

> NOTE: The previous full cheatsheet was lost on 2026-05-09 due to a disk-full
> Edit failure that truncated this file. Only Appendix C below was rewritten.

## Appendix C — `build-all` interactive menu (inside payload-builder)

Single encoder pass, then per-selection patch + compile. All outputs land in
`docker/payload-output/`. Cradle-using payloads also drop `delivery/encrypted.bin`,
`delivery/keydata.txt`, and `delivery/ps_runner_cradle.ps1`.

| # | Output | Mode | HTTP at runtime? |
|---|---|---|---|
| 1 | `05_aes_process_hollowing.exe` | AES + hollowing, embedded | no |
| 2 | `06_aes_basic_runner.exe` | AES + VirtualAlloc, embedded | no |
| 3 | `applocker_msbuild.csproj` | **shellcode** (embedded ~559 KB) | no |
| 4 | `clm_bypass_msbuild.csproj` | cradle (downloads `ps_runner_cradle.ps1`) | yes |
| 5 | `vba_runner_wmi_dechain.vba` | WMI → cmd → certutil → MSBuild chain | yes (.csproj fetch) |
| 6 | `hta_dropper.hta` | mshta → certutil → MSBuild | yes (.csproj fetch) |
| 7 | `cmd_webshell.aspx` | runtime `?cmd=` param | n/a |
| 8 | `installutil_bypass.cs` | source only — compile on target | yes (cradle fetch) |
| 9 | `vba_runner_aes.vba` | **inline AES** (`Array(...)` body, ~544 KB) — ASR-resistant fallback | **no** |
| A | all of the above | | |
| C | cradle-only — patch IPs in cradle + delivery files | | |

### When to pick option [9]

Defender ASR / WDAC blocks Office from spawning any child process (WMI,
WScript.Shell, Shell() all denied). The macro decrypts AES via .NET COM and
runs shellcode inside `WINWORD.EXE` itself — no child process, no HTTP at
runtime.

Salt and IV are inlined as single-line `Array(...)` literals. The ciphertext
is spread across ~1040 single-line `Array(...)` chunks (100 bytes each, no
`_` continuations) so Word's VBA compiler doesn't trip its per-statement
continuation cap.

**Method-B (PowerShell bridge) is stripped during patching.** The source
template (`payloads/vba_macros/vba_runner_aes.vba`) ships with a fallback
`FallbackPowerShellBridge` Sub that builds a giant PowerShell command via
33 chained `& _` continuations and runs it via WMI. That chain exceeds VBA's
24-continuation cap and prevents the entire module from compiling, and on
ASR-locked targets it can't run anyway (it spawns a child process). So
`patch_vba_aes()` deletes the Sub, the `ArrayToHexPS` helper it uses, and
replaces the call site in `MainExploit` with `Exit Sub`. Result: pure
inline AES, Method A only.

### Run

```bash
cd ~/Desktop/AA-osep_toolkit_docker/docker
./scripts/payload-shell.sh        # drop into the container
build-all                         # interactive prompts
```

### Output paths

```
docker/payload-output/05_aes_process_hollowing.exe       # [1]
docker/payload-output/06_aes_basic_runner.exe            # [2]
docker/payload-output/applocker_msbuild.csproj           # [3]
docker/payload-output/clm_bypass_msbuild.csproj          # [4]
docker/payload-output/vba_runner_wmi_dechain.vba         # [5]
docker/payload-output/hta_dropper.hta                    # [6]
docker/payload-output/cmd_webshell.aspx                  # [7]
docker/payload-output/installutil_bypass.cs              # [8]
docker/payload-output/vba_runner_aes.vba                 # [9]
docker/payload-output/delivery/encrypted.bin             # cradle blob (3,4,5,6,8)
docker/payload-output/delivery/keydata.txt               # password|iter|salt_hex|iv_hex
docker/payload-output/delivery/ps_runner_cradle.ps1      # cradle .ps1 (3,4,5,6,8)
```
