@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1

set "PART=%~1"
if not defined PART set "PART=xc7a35tcpg236-1"
set "ROUTE=%~2"
if not defined ROUTE set "ROUTE=1"
if "%ROUTE%"=="0" goto setup_tools
if "%ROUTE%"=="1" goto setup_tools
echo Usage: run_vivado.bat [PART] [0 for synthesis or 1 for route]
exit /b 1

:setup_tools
if defined VIVADO_BIN goto use_bin
where /q vivado
if not errorlevel 1 goto check_tools
call :find_install "%SystemDrive%\AMDDesignTools\Vivado"
call :find_install "%SystemDrive%\AMDDesignTools"
call :find_install "%SystemDrive%\Xilinx\Vivado"
if not defined VIVADO_BIN goto missing_tool

:use_bin
if not exist "%VIVADO_BIN%\vivado.bat" if not exist "%VIVADO_BIN%\vivado.exe" goto missing_tool
set "PATH=%VIVADO_BIN%;%PATH%"

:check_tools
for %%T in (vivado xvlog xelab xsim) do (
    where /q %%T || goto missing_tool
)
set "RUN=%CD%\build_vivado\run_%RANDOM%_%RANDOM%"
set "SIM=%RUN%\sim"
mkdir "%SIM%" || goto fail
where vivado xvlog xelab xsim > "%RUN%\tools.txt"

call xvlog -sv rtl\rv32_decode.sv rtl\rv32_alu.sv rtl\rv32_pipeline.sv rtl\rv32_axi_master.sv rtl\axi_lite_apb_bridge.sv rtl\apb_gpio.sv rtl\rv32_soc.sv rtl\rv32_demo_top.sv tb\tb_soc.sv tb\tb_bridge.sv tb\tb_demo_top.sv tb\tb_soc_reset.sv -log "%SIM%\compile.log"
if errorlevel 1 goto fail

call :elaborate tb_soc portfolio_soc_sim || goto fail
for /d %%D in (programs\*) do (
    if /i "%%~nxD"=="directed" (
        call xsim portfolio_soc_sim -testplusarg "CASE=programs/%%~nxD" -tclbatch scripts/xsim_wave.tcl -wdb "%SIM%\directed.wdb" -onerror quit -onfinish quit -log "%SIM%\%%~nxD.log"
    ) else (
        call xsim portfolio_soc_sim -testplusarg "CASE=programs/%%~nxD" -runall -onerror quit -onfinish quit -log "%SIM%\%%~nxD.log"
    )
    if errorlevel 1 goto fail
    findstr /l /c:"PASS case=programs/%%~nxD serial=0" "%SIM%\%%~nxD.log" >nul || goto fail
)
if not exist "%SIM%\directed.wdb" goto fail

call :elaborate tb_soc portfolio_serial_sim -generic_top "SERIAL=1" || goto fail
call xsim portfolio_serial_sim -testplusarg "CASE=programs/directed" -runall -onerror quit -onfinish quit -log "%SIM%\serial.log"
if errorlevel 1 goto fail
findstr /l /c:"PASS case=programs/directed serial=1" "%SIM%\serial.log" >nul || goto fail

call :elaborate tb_bridge portfolio_bridge_sim || goto fail
call xsim portfolio_bridge_sim -tclbatch scripts/xsim_wave.tcl -wdb "%SIM%\bridge.wdb" -onerror quit -onfinish quit -log "%SIM%\bridge.log"
if errorlevel 1 goto fail
findstr /l /c:"PASS bridge" "%SIM%\bridge.log" >nul || goto fail
if not exist "%SIM%\bridge.wdb" goto fail

call :elaborate tb_bridge portfolio_bridge_nowait_sim -generic_top "APB_WAIT=0" || goto fail
call :simulate portfolio_bridge_nowait_sim "PASS bridge" || goto fail
call :elaborate tb_soc_reset portfolio_reset_sim || goto fail
call :simulate portfolio_reset_sim "PASS reset" || goto fail
call :elaborate tb_demo_top portfolio_demo_sim || goto fail
call :simulate portfolio_demo_sim "PASS demo" || goto fail

echo Simulations passed. Starting out-of-context synthesis for %PART%.
call vivado -mode batch -source scripts\vivado_synth.tcl -log "%RUN%\vivado.log" -journal "%RUN%\vivado.jou" -tclargs "%PART%" "%ROUTE%" "%RUN%"
if errorlevel 1 goto fail
findstr /l /c:"PORTFOLIO_FLOW_COMPLETED" "%RUN%\vivado.log" >nul || goto fail
echo Reports and checkpoints are in "%RUN%\synth_%PART%".
exit /b 0

:elaborate
if "%~3"=="" (
    call xelab --timescale 1ns/1ps work.%~1 -s %~2 -debug typical -log "%SIM%\elab_%~2.log"
) else (
    call xelab --timescale 1ns/1ps work.%~1 -s %~2 -debug typical -log "%SIM%\elab_%~2.log" %~3 "%~4"
)
exit /b %errorlevel%

:simulate
call xsim %~1 -runall -onerror quit -onfinish quit -log "%SIM%\%~1.log"
if errorlevel 1 exit /b 1
findstr /l /c:"%~2" "%SIM%\%~1.log" >nul
exit /b %errorlevel%

:find_install
if defined VIVADO_BIN exit /b 0
if not exist "%~1\" exit /b 0
for /f "delims=" %%D in ('dir /b /ad /o-n "%~1" 2^>nul') do (
    if not defined VIVADO_BIN if exist "%~1\%%D\bin\vivado.bat" set "VIVADO_BIN=%~1\%%D\bin"
    if not defined VIVADO_BIN if exist "%~1\%%D\Vivado\bin\vivado.bat" set "VIVADO_BIN=%~1\%%D\Vivado\bin"
)
exit /b 0

:missing_tool
echo Vivado or XSim was not found. Set VIVADO_BIN to the installed Vivado bin directory.
exit /b 1

:fail
echo Flow failed. Inspect "%RUN%".
exit /b 1
