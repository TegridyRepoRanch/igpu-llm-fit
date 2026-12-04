# Qwen3.6-35B-A3B on a Radeon 890M (Windows, 32 GB): will it fit, and how fast

Qwen3.6-35B-A3B, a 35B mixture-of-experts model with 3B active per token, runs at 33-38 tok/s on the integrated graphics of a Ryzen AI 9 HX 470 mini PC, on Windows, with llama.cpp on Vulkan. Getting that speed was the easy part. Most of my time went into working out which files fit in memory, so this repo has those numbers and a small script that tells you which file fits on your machine before you download 20 GB.

## Check your machine

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\will-it-fit.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\will-it-fit.ps1 -Context 65536 -NoDraft
```

It reads two numbers from Windows (RAM it can see, dedicated graphics memory from the registry), subtracts what's already on the GPU, and changes nothing. Output on the test machine at the 16 GB setting, 32K context:

```
File             GiB   Needs   Margin  Verdict
UD-Q2_K_XL     11.71   13.26     8.50  fits
UD-Q3_K_M      15.93   17.48     4.28  fits
UD-IQ4_XS      16.96   18.51     3.25  fits
UD-Q4_K_S      19.92   21.47     0.29  too close to call
UD-Q4_K_M      21.11   22.66    -0.90  will not load
```

Those verdicts match what happened. Q4_K_M at 32K failed twice with `ErrorOutOfDeviceMemory`, and Q4_K_S loaded on its own but died when another program held 3.5 GiB of graphics memory.

## The sum

On Windows an integrated GPU has two pools, the dedicated amount set in the BIOS and a shared pool that's half of the RAM Windows can still see.

```
Room        = (dedicated + half of visible RAM) x 0.95 - graphics memory already in use
Load needs  = file + 0.75 GiB + 25 MB per 1K context   (MTP draft head on, about 0.7 GiB less with it off)
```

| Dedicated setting (32 GB machine) | Windows sees | Room before anything else |
|---|---|---|
| 8 GB | 23.65 GiB | 18.8 GiB |
| 16 GB | 15.65 GiB | 22.6 GiB (measured) |
| 24 GB | 7.65 GiB | 26.4 GiB (arithmetic only) |

Each extra GB of dedicated memory gives the GPU half a GB and takes a whole one from Windows. Whatever lands in the shared pool is your RAM too, and at the 16 GB setting the Q4_K_S file left 0.4 GiB free with two browsers open.

Don't trust `Win32_VideoController.AdapterRAM` for the dedicated amount. It's a 32-bit field and reads 4.0 with the setting at 16.

## Speed

Idle machine, 200 tokens out, timed from the client. The last column is a 1,200-token answer.

| File | Size | tok/s | Long answer |
|---|---|---|---|
| UD-Q2_K_XL | 11.7 GiB | 49.6-52.9 | 44.1 |
| UD-Q3_K_M | 15.9 GiB | 39.3-40.7 | 34.5 |
| UD-IQ4_XS | 17.0 GiB | 38.0-38.6 | 33.0 (24.5 without `--spec-type draft-mtp`) |
| UD-Q4_K_S | 19.9 GiB | 36.7-39.2 | 32.5 (25.1-25.4 without) |

```
llama-server -m Qwen3.6-35B-A3B-UD-IQ4_XS.gguf -ngl 99 -c 32768 -np 1 --spec-type draft-mtp --host 127.0.0.1 --port 8080
```

The MTP files only use their draft head if you pass `--spec-type draft-mtp`. Pass it with a file that has no head and the server refuses to start.

Setup: Radeon 890M (driver 32.0.31035.1003), 32 GB, Windows 11, llama.cpp b12858 (Vulkan), unsloth's MTP GGUFs, everything on the iGPU. CPU boost off (2.0 GHz cap).

## Does the bigger file answer better?

40 machine-checked tasks (arithmetic, small Python functions with hidden tests, invoice-to-JSON, instructions, logic), three seeds each, thinking off:

| File | Seed 1 | Seed 2 | Seed 3 |
|---|---|---|---|
| Q4_K_S | 33 | 36 | 38 |
| IQ4_XS | 28 | 37 | 37 |
| Q3_K_M | 30 | 36 | 36 |
| Q2_K_XL | 35 | 28 | 28 |

I can't tell the three larger files apart. Most of the swing is in the invoice tasks. When the model wrote out the sums before the JSON it was right 72 of 76 times, and when it went straight to JSON, 7 of 44.

## More

- Free 2-page cheat sheet with the full memory tables: https://tegridyreporanch.gumroad.com/l/will-it-fit
- The full pack ($9), with the guide, a setup script that checks the fit per pool, downloads llama.cpp and the model with SHA-256 checks and writes double-click launchers, plus the benchmark client and the logs of every run: https://tegridyreporanch.gumroad.com/l/local-llm-mini-pc

All of this is one machine, one model family and one driver. If you run the script on something else, an issue with your numbers is welcome, other iGPUs especially.

## License

`will-it-fit.ps1` is MIT. llama.cpp is by ggml-org and contributors, Qwen3.6-35B-A3B is by the Qwen team (Apache-2.0), and the GGUF files are unsloth's.
