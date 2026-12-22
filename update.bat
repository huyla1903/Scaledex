@echo off
@rem @title        Scaledex - update data
@rem @version      0.1.3
@rem @author       La Gia Huy
@rem @since        2026-11-15
@rem @updated      2026-12-22
@rem @engine       Windows batch (cmd.exe)
@rem @target       Windows; Python 3, Node.js 18+, git, GitHub CLI (gh) logged in
@rem @about        Picks up new Pokemon Scale World sets in one go:
@rem               1. scraper/build_data.py --refresh-index (new figures, sets, prices)
@rem               2. tools/check.mjs (stops on broken data or JS), then
@rem                  tools/build.mjs (rebuilds dist/pwa and dist/scaledex)
@rem               3. asks before publishing: commits and pushes data/scaledex.json,
@rem                  then uploads the images release (tools/upload_images.ps1),
@rem                  which rebuilds the live web app.
@rem               Copy dist/scaledex into your vault's plugins folder yourself afterwards.
@rem               Node.js not on PATH? Set NODE_DIR to its folder (default: the portable
@rem               copy in %USERPROFILE%\Documents\Portable\nodejs).
@rem @changelog    0.1.3  fix the publish/upload prompts (a set /p prompt starting with = fails)
@rem               0.1.2  use portable Node.js (NODE_DIR) when node is not on PATH;
@rem                      publish only from main; offer an images-only upload
@rem               0.1.1  run tools/check.mjs before building and publishing
setlocal
cd /d "%~dp0"
title Scaledex update

rem Portable Node.js: used only when node is not already on PATH
if not defined NODE_DIR set "NODE_DIR=%USERPROFILE%\Documents\Portable\nodejs"
where node >nul 2>nul || (if exist "%NODE_DIR%\node.exe" set "PATH=%NODE_DIR%;%PATH%")

for %%T in (python node git gh) do (
  where %%T >nul 2>nul || (echo %%T was not found on PATH. Install it and try again. & goto :fail)
)

echo.
echo === 1/3  Reading the official dex, Bandai Candy and Premium Bandai pages ===
echo     (only new or changed pages are downloaded; this can take a few minutes)
python scraper\build_data.py --refresh-index || goto :fail

echo.
echo === 2/3  Building the web app and the Obsidian plugin ===
node tools\check.mjs || goto :fail
node tools\build.mjs || goto :fail

echo.
echo === What changed ===
git status --short data\scaledex.json
git diff --quiet -- data\scaledex.json
if errorlevel 1 goto :changed

rem No data changes, but the scraper may still have re-downloaded or fixed pictures
echo No data changes.
call :onmain || goto :done
echo.
set "ANSWER="
echo === 3/3  Upload images ===
set /p "ANSWER=Upload the images anyway (only needed if pictures were fixed)? [Y/N] "
if /i not "%ANSWER%"=="Y" (
  echo Nothing published. The live site is already up to date.
  goto :done
)
powershell -NoProfile -ExecutionPolicy Bypass -File tools\upload_images.ps1 || goto :fail
echo.
echo Images uploaded. The live site updates in about a minute: https://huyla1903.github.io/Scaledex/
goto :done

:changed
git diff --stat -- data\scaledex.json
call :onmain || goto :done

echo.
set "ANSWER="
echo === 3/3  Publish ===
set /p "ANSWER=Publish to GitHub now (push data + upload images)? [Y/N] "
if /i not "%ANSWER%"=="Y" (
  echo Not published. Run update.bat again when you want to publish.
  goto :done
)

for /f %%D in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"') do set "TODAY=%%D"
git add data\scaledex.json || goto :fail
git commit -m "Data update %TODAY%" || goto :fail
git push || goto :fail
powershell -NoProfile -ExecutionPolicy Bypass -File tools\upload_images.ps1 || goto :fail
echo.
echo Published. The live site updates in about a minute: https://huyla1903.github.io/Scaledex/

:done
echo.
echo The Obsidian plugin is in dist\scaledex - copy it to your vault's .obsidian\plugins\scaledex folder.
echo.
pause
exit /b 0

:fail
echo.
echo Something went wrong - see the messages above. Nothing after the failed step was run.
echo.
pause
exit /b 1

rem Publishing pushes to the live site, so it only runs from main
:onmain
set "BRANCH="
for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD') do set "BRANCH=%%B"
if /i "%BRANCH%"=="main" exit /b 0
echo.
echo You are on branch "%BRANCH%", not main. Publishing only runs from main.
echo Merge your branch, run "git switch main", then run update.bat again.
exit /b 1
