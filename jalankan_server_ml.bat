@echo off
title DaunSehat - Server REST Machine Learning
cd /d "%~dp0"

echo ==============================================================
echo   DAUNSEHAT - LAYANAN REST MACHINE LEARNING (/api/v1/predict)
echo ==============================================================
echo.
echo Alamat IP lokal komputer ini (masukkan salah satu IP Wi-Fi/LAN
echo berikut pada menu Profil -^> Pengaturan Server ML di HP Anda,
echo dengan akhiran :8000, contoh http://192.168.1.10:8000):
echo.
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /i "IPv4"') do (
    echo   -^> http://%%a:8000
)
echo.
echo Pastikan HP dan Laptop terhubung ke Wi-Fi / Hotspot yang sama!
echo Tekan Ctrl+C untuk menghentikan server.
echo ==============================================================
echo.

if not exist "backend\.venv\Scripts\python.exe" (
    echo [ERROR] Virtual environment belum ditemukan di backend\.venv
    pause
    exit /b 1
)

backend\.venv\Scripts\python.exe -m uvicorn backend.app:app --host 0.0.0.0 --port 8000
pause
