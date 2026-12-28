@echo off
rem Second run for comparison: Forward+ on Direct3D 12. The first start can take longer.
cd /d "%~dp0"
start "" "MAO-Render-Bench.exe" --rendering-method forward_plus --rendering-driver d3d12 -- --expect=d3d12
