Echoes of the Fallen Age — Windows 클라이언트 / Windows client
버전 / Version: @VERSION@
채널 / Channel: @CHANNEL@

[한국어]

1. 실행
   폴더의 "@EXE@" 를 실행합니다. 폴더 안 파일은 함께 두어야 합니다.
   @TARGET_KO@

2. "Windows의 PC 보호" 경고가 나올 때
   이 실행 파일은 코드 서명을 하지 않았습니다. 처음 실행할 때 Microsoft Defender
   SmartScreen 이 경고를 보일 수 있습니다.
   - 경고 창의 "추가 정보" 를 누른 뒤 "실행" 을 누릅니다.
   - zip 으로 받았다면 압축을 풀기 전에 zip 파일 속성에서 "차단 해제" 를 체크하면
     경고가 줄어듭니다.
   - 실행하기 전에 아래 3번으로 파일이 받은 그대로인지 확인할 수 있습니다.

3. 파일 확인(체크섬)
   SHA256SUMS.txt 에 폴더 안 파일의 SHA-256 값이 있습니다. 명령 프롬프트에서:
     certutil -hashfile "@EXE@" SHA256
   PowerShell 에서:
     Get-FileHash ".\@EXE@" -Algorithm SHA256
   출력 값이 SHA256SUMS.txt 의 같은 파일 줄과 같아야 합니다(대소문자는 무시).
   다르면 실행하지 말고 다시 받으세요.

4. 접속 대상 바꾸기
   설정 파일 %APPDATA%\Godot\app_userdata\Echoes of the Fallen Age\client.cfg 의
   [network] 에서 profile="custom" 으로 두고 host, port, secure 를 적거나,
   명령줄로 --profile=dev 또는 --profile=production 을 줍니다.

5. 버전 정보
   version.json 에 버전, 채널, 커밋, 빌드 시각이 있습니다.
   licenses/ 에는 게임에 든 글꼴(Noto, SIL Open Font License 1.1)의 라이선스가 있습니다.

[English]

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
   In %APPDATA%\Godot\app_userdata\Echoes of the Fallen Age\client.cfg set
   profile="custom" under [network] and fill in host, port and secure, or pass
   --profile=dev or --profile=production on the command line.

5. Version information
   version.json records the version, channel, commit and build time.
   licenses/ holds the licenses of the bundled fonts (Noto, SIL Open Font
   License 1.1).
