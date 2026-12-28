@echo off
rem Default: Forward+ on Vulkan. Same as double-clicking MAO-Render-Bench.exe.
cd /d "%~dp0"
start "" "MAO-Render-Bench.exe" --rendering-method forward_plus --rendering-driver vulkan -- --expect=vulkan
