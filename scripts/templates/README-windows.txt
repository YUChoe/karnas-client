The Karnas Chronicles — Windows client
Version: @VERSION@
Channel: @CHANNEL@

1. Running
   Run "@EXE@". Keep all files in this folder together.
   @TARGET_EN@

2. "Windows protected your PC" warning
   This executable is not code-signed, so Microsoft Defender SmartScreen may warn
   you on first launch.
   - Click "More info", then "Run anyway".
   - If you downloaded a zip, ticking "Unblock" in the zip file's Properties
     before extracting reduces the warning.
   - You can verify the files first with step 3.

3. Verifying files (checksums)
   SHA256SUMS.txt lists the SHA-256 of every file in this folder.
   Command Prompt:
     certutil -hashfile "@EXE@" SHA256
   PowerShell:
     Get-FileHash ".\@EXE@" -Algorithm SHA256
   The value must match the line for the same file in SHA256SUMS.txt (case
   does not matter). If it differs, do not run it; download it again.

4. Changing the server
   In %APPDATA%\Godot\app_userdata\The Karnas Chronicles\client.cfg set
   profile="custom" under [network] and fill in host, port and secure, or pass
   --profile=dev or --profile=production on the command line.

5. Version information
   version.json records the version, channel, commit and build time.
   licenses/ holds the licenses of the bundled fonts (Noto, SIL Open Font
   License 1.1).
