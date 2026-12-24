@echo off
start "" "C:\Program Files (x86)\Microsoft Visual Studio\Installer\vs_installer.exe" modify --installPath "C:\Program Files\Microsoft Visual Studio\2022\Community" --add Microsoft.VisualStudio.Component.Windows10SDK.20348 --quiet --norestart
echo started > "H:\hitham\grocery system v1\vs_sdk_started.txt"
exit /b 0
