@echo off
chcp 850 >nul
setlocal enabledelayedexpansion
title YubikeyWatchdog - Gestionnaire

net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -Command "Start-Process -FilePath 'cmd.exe' -ArgumentList '/k cd /d \"%cd%\" & \"%~f0\"' -Verb RunAs"
    exit /b 0
)

:: =========================================================
:: VARIABLES GLOBALES
:: =========================================================

set "INSTALL_DIR=C:\Program Files\Yubico\Yubikey Watchdog"
set "SOURCE_DIR=%~dp0"
set "PAYLOAD_SOURCE=%SOURCE_DIR%payload"
set "README_SOURCE=%SOURCE_DIR%README.md"
set "LOG_DIR=C:\ProgramData\YubikeyWatchdog\Logs"

if "%SOURCE_DIR:~-1%"=="\" set "SOURCE_DIR=%SOURCE_DIR:~0,-1%"

for /f %%a in ('echo prompt $E ^| cmd') do set "ESC=%%a"
set "GREEN=%ESC%[92m"
set "RED=%ESC%[91m"
set "YELLOW=%ESC%[93m"
set "CYAN=%ESC%[96m"
set "WHITE=%ESC%[97m"
set "GRAY=%ESC%[90m"
set "RESET=%ESC%[0m"
set "BOLD=%ESC%[1m"

goto menu

:: =========================================================
:: MENU PRINCIPAL
:: =========================================================
:menu
cls
echo.
echo  %CYAN%%BOLD%YubikeyWatchdog%RESET%
echo  %GRAY%============================================%RESET%
echo.

set "SERVICE_INSTALLED=0"
set "SERVICE_STATE=NON INSTALLE"
sc query YubikeyWatchdog >nul 2>&1
if %errorlevel% equ 0 (
    set "SERVICE_INSTALLED=1"
    sc query YubikeyWatchdog | find "RUNNING" >nul 2>&1
    if !errorlevel! equ 0 (
        set "SERVICE_STATE=RUNNING"
    ) else (
        set "SERVICE_STATE=STOPPED"
    )
)

if "%SERVICE_STATE%"=="RUNNING" (
    echo  Service   : %GREEN%ACTIF%RESET%
) else if "%SERVICE_STATE%"=="STOPPED" (
    echo  Service   : %YELLOW%ARRETE%RESET%
) else (
    echo  Service   : %RED%NON INSTALLE%RESET%
)

set "DOSSIER_ETAT=ABSENT"
if exist "%INSTALL_DIR%" (
    if exist "%INSTALL_DIR%\payload\nssm.exe" if exist "%INSTALL_DIR%\payload\script\watchdog.ps1" (
        set "DOSSIER_ETAT=COMPLET"
    ) else (
        set "DOSSIER_ETAT=INCOMPLET"
    )
)

if "%DOSSIER_ETAT%"=="COMPLET" (
    echo  Dossier   : %GREEN%COMPLET%RESET%
) else if "%DOSSIER_ETAT%"=="INCOMPLET" (
    echo  Dossier   : %YELLOW%INCOMPLET%RESET%
) else (
    echo  Dossier   : %RED%ABSENT%RESET%
)

set "UPDATE_DISPO=0"
if "%DOSSIER_ETAT%"=="COMPLET" (
    fc /b "%PAYLOAD_SOURCE%\nssm.exe" "%INSTALL_DIR%\payload\nssm.exe" >nul 2>&1
    if !errorlevel! neq 0 set "UPDATE_DISPO=1"
    fc /b "%PAYLOAD_SOURCE%\script\watchdog.ps1" "%INSTALL_DIR%\payload\script\watchdog.ps1" >nul 2>&1
    if !errorlevel! neq 0 set "UPDATE_DISPO=1"
)

echo.
echo  %GRAY%============================================%RESET%
echo.

set "OPT=1"
set "MENU_INSTALL="
set "MENU_UPDATE="
set "MENU_START="
set "MENU_STOP="
set "MENU_RESTART="
set "MENU_EDIT="
set "MENU_LOGS="
set "MENU_UNINSTALL="
set "MENU_QUIT="

if "%DOSSIER_ETAT%"=="ABSENT" (
    echo   %WHITE%!OPT!.%RESET% Installer
    set "MENU_INSTALL=!OPT!"
    set /a OPT+=1
) else (
    if "%UPDATE_DISPO%"=="1" (
        echo   %WHITE%!OPT!.%RESET% Mettre a jour
        set "MENU_UPDATE=!OPT!"
        set /a OPT+=1
    )
)

if "%SERVICE_STATE%"=="STOPPED" (
    echo   %WHITE%!OPT!.%RESET% Demarrer le service
    set "MENU_START=!OPT!"
    set /a OPT+=1
)

if "%SERVICE_STATE%"=="RUNNING" (
    echo   %WHITE%!OPT!.%RESET% Arreter le service
    set "MENU_STOP=!OPT!"
    set /a OPT+=1

    echo   %WHITE%!OPT!.%RESET% Redemarrer le service
    set "MENU_RESTART=!OPT!"
    set /a OPT+=1
)

if not "%SERVICE_STATE%"=="NON INSTALLE" (
    echo   %WHITE%!OPT!.%RESET% Editer le service ^(nssm edit^)
    set "MENU_EDIT=!OPT!"
    set /a OPT+=1

    echo   %WHITE%!OPT!.%RESET% Voir les logs en temps reel
    set "MENU_LOGS=!OPT!"
    set /a OPT+=1
)

if not "%SERVICE_STATE%"=="NON INSTALLE" (
    set "MENU_UNINSTALL=!OPT!"
    echo   %WHITE%!OPT!.%RESET% Desinstaller
    set /a OPT+=1
) else if "%DOSSIER_ETAT%"=="INCOMPLET" (
    set "MENU_UNINSTALL=!OPT!"
    echo   %WHITE%!OPT!.%RESET% Desinstaller
    set /a OPT+=1
) else if "%DOSSIER_ETAT%"=="COMPLET" (
    set "MENU_UNINSTALL=!OPT!"
    echo   %WHITE%!OPT!.%RESET% Desinstaller
    set /a OPT+=1
)

set "MENU_QUIT=!OPT!"
echo   %WHITE%!OPT!.%RESET% Quitter
echo.

set /p "CHOIX=Choix : "

if defined MENU_INSTALL if "%CHOIX%"=="%MENU_INSTALL%" goto install
if defined MENU_UPDATE if "%CHOIX%"=="%MENU_UPDATE%" goto install
if defined MENU_START if "%CHOIX%"=="%MENU_START%" goto start_service
if defined MENU_STOP if "%CHOIX%"=="%MENU_STOP%" goto stop_service
if defined MENU_RESTART if "%CHOIX%"=="%MENU_RESTART%" goto restart_service
if defined MENU_EDIT if "%CHOIX%"=="%MENU_EDIT%" goto edit_service
if defined MENU_LOGS if "%CHOIX%"=="%MENU_LOGS%" goto show_logs
if defined MENU_UNINSTALL if "%CHOIX%"=="%MENU_UNINSTALL%" goto uninstall_menu
if defined MENU_QUIT if "%CHOIX%"=="%MENU_QUIT%" goto fin

goto menu

:: =========================================================
:: INSTALLATION
:: =========================================================
:install
cls
echo.
echo  %CYAN%Installation en cours...%RESET%
echo.

if "%SERVICE_STATE%"=="RUNNING" (
    echo  Arret du service existant...
    "%INSTALL_DIR%\payload\nssm.exe" stop YubikeyWatchdog >nul 2>&1
    set "TRIES=0"
    :wait_stop_install
    sc query YubikeyWatchdog | find "STOPPED" >nul 2>&1
    if !errorlevel! equ 0 goto stop_ok_install
    timeout /t 1 /nobreak >nul
    set /a TRIES+=1
    if !TRIES! lss 20 goto wait_stop_install
    :stop_ok_install
    "%INSTALL_DIR%\payload\nssm.exe" remove YubikeyWatchdog confirm >nul 2>&1
    timeout /t 1 /nobreak >nul
)

if not exist "%INSTALL_DIR%" mkdir "%INSTALL_DIR%" >nul 2>&1

echo  Copie des fichiers...
xcopy "%PAYLOAD_SOURCE%" "%INSTALL_DIR%\payload" /E /I /Y >nul 2>&1
if %errorlevel% neq 0 (
    echo  %RED%Erreur lors de la copie des fichiers.%RESET%
    pause
    goto menu
)

:: Copie robuste du script PowerShell via .NET pour preserver l'encodage UTF-8
powershell -NoProfile -Command "Copy-Item -Path '%PAYLOAD_SOURCE%\script\watchdog.ps1' -Destination '%INSTALL_DIR%\payload\script\watchdog.ps1' -Force" >nul 2>&1

copy "%README_SOURCE%" "%INSTALL_DIR%\README.md" /Y >nul 2>&1

echo  Installation du service...
"%INSTALL_DIR%\payload\nssm.exe" install YubikeyWatchdog powershell.exe "-NoProfile -ExecutionPolicy Bypass -File \"%INSTALL_DIR%\payload\script\watchdog.ps1\"" >nul 2>&1
"%INSTALL_DIR%\payload\nssm.exe" set YubikeyWatchdog AppDirectory "%INSTALL_DIR%\payload\script" >nul 2>&1
"%INSTALL_DIR%\payload\nssm.exe" set YubikeyWatchdog Start SERVICE_AUTO_START >nul 2>&1
"%INSTALL_DIR%\payload\nssm.exe" set YubikeyWatchdog Description "Surveille la presence de la Yubikey et deconnecte la session en cas de retrait." >nul 2>&1

echo  Demarrage du service...
"%INSTALL_DIR%\payload\nssm.exe" start YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_run_install
sc query YubikeyWatchdog | find "RUNNING" >nul 2>&1
if !errorlevel! equ 0 goto run_ok_install
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_run_install

:run_ok_install
echo.
echo  %GREEN%Installation terminee avec succes.%RESET%
echo.
pause
goto menu

:: =========================================================
:: DEMARRER LE SERVICE
:: =========================================================
:start_service
cls
echo.
echo  %CYAN%Demarrage du service...%RESET%
echo.

"%INSTALL_DIR%\payload\nssm.exe" start YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_run_start
sc query YubikeyWatchdog | find "RUNNING" >nul 2>&1
if !errorlevel! equ 0 goto run_ok_start
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_run_start

:run_ok_start
echo  %GREEN%Service demarre.%RESET%
echo.
pause
goto menu

:: =========================================================
:: ARRETER LE SERVICE
:: =========================================================
:stop_service
cls
echo.
echo  %CYAN%Arret du service...%RESET%
echo.

"%INSTALL_DIR%\payload\nssm.exe" stop YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_stop_stop
sc query YubikeyWatchdog | find "STOPPED" >nul 2>&1
if !errorlevel! equ 0 goto stop_ok_stop
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_stop_stop

:stop_ok_stop
echo  %GREEN%Service arrete.%RESET%
echo.
pause
goto menu

:: =========================================================
:: REDEMARRER LE SERVICE
:: =========================================================
:restart_service
cls
echo.
echo  %CYAN%Redemarrage du service...%RESET%
echo.

"%INSTALL_DIR%\payload\nssm.exe" restart YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_run_restart
sc query YubikeyWatchdog | find "RUNNING" >nul 2>&1
if !errorlevel! equ 0 goto run_ok_restart
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_run_restart

:run_ok_restart
echo  %GREEN%Service redemarre.%RESET%
echo.
pause
goto menu

:: =========================================================
:: EDITER LE SERVICE (nssm edit)
:: =========================================================
:edit_service
cls
echo.
echo  %CYAN%Ouverture de l'editeur NSSM...%RESET%
echo.
"%INSTALL_DIR%\payload\nssm.exe" edit YubikeyWatchdog
echo.
pause
goto menu

:: =========================================================
:: VOIR LES LOGS EN TEMPS REEL
:: =========================================================
:show_logs
cls
echo.
echo  %CYAN%Affichage des logs en temps reel (Ctrl+C pour quitter)...%RESET%
echo.

set "TODAY_LOG=%LOG_DIR%\watchdog_%date:~-4%-%date:~3,2%-%date:~0,2%.log"

if not exist "%LOG_DIR%" (
    echo  %RED%Le dossier de logs n'existe pas encore : %LOG_DIR%%RESET%
    echo.
    pause
    goto menu
)

powershell -NoProfile -Command "Get-Content -Path (Get-ChildItem -Path '%LOG_DIR%' -Filter 'watchdog_*.log' | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName -Wait -Tail 50"

echo.
pause
goto menu

:: =========================================================
:: MENU DESINSTALLATION
:: =========================================================
:uninstall_menu
cls
echo.
echo  %CYAN%%BOLD%Desinstallation%RESET%
echo  %GRAY%============================================%RESET%
echo.
echo   %WHITE%1.%RESET% Supprimer uniquement le service
echo   %WHITE%2.%RESET% Supprimer le service et le dossier
echo   %WHITE%3.%RESET% Annuler
echo.
set /p "UCHOIX=Choix : "

if "%UCHOIX%"=="1" goto uninstall_service_only
if "%UCHOIX%"=="2" goto uninstall_complete
if "%UCHOIX%"=="3" goto menu

goto uninstall_menu

:: =========================================================
:: DESINSTALLATION - SERVICE UNIQUEMENT
:: =========================================================
:uninstall_service_only
cls
echo.
echo  %CYAN%Suppression du service en cours...%RESET%
echo.

"%INSTALL_DIR%\payload\nssm.exe" stop YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_stop_uso
sc query YubikeyWatchdog | find "STOPPED" >nul 2>&1
if !errorlevel! equ 0 goto stop_ok_uso
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_stop_uso

:stop_ok_uso
"%INSTALL_DIR%\payload\nssm.exe" remove YubikeyWatchdog confirm >nul 2>&1

echo.
echo  %GREEN%Service supprime.%RESET%
echo  %GRAY%Le dossier d'installation a ete conserve.%RESET%
echo.
pause
goto menu

:: =========================================================
:: DESINSTALLATION - SERVICE + DOSSIER
:: =========================================================
:uninstall_complete
cls
echo.
echo  %CYAN%Suppression complete en cours...%RESET%
echo.

"%INSTALL_DIR%\payload\nssm.exe" stop YubikeyWatchdog >nul 2>&1

set "TRIES=0"
:wait_stop_uc
sc query YubikeyWatchdog | find "STOPPED" >nul 2>&1
if !errorlevel! equ 0 goto stop_ok_uc
timeout /t 1 /nobreak >nul
set /a TRIES+=1
if !TRIES! lss 20 goto wait_stop_uc

:stop_ok_uc
"%INSTALL_DIR%\payload\nssm.exe" remove YubikeyWatchdog confirm >nul 2>&1
timeout /t 1 /nobreak >nul

rmdir /S /Q "%INSTALL_DIR%" >nul 2>&1

if exist "%INSTALL_DIR%" (
    echo  %RED%Erreur : impossible de supprimer le dossier.%RESET%
    echo  %RED%Il est peut-etre utilise par un autre programme.%RESET%
) else (
    echo  %GREEN%Dossier supprime.%RESET%
)

echo.
pause
goto menu

:: =========================================================
:: FIN
:: =========================================================
:fin
exit /b 0