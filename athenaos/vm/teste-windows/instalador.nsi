; Instalador de teste (NSIS): instala o ola.exe, cria o atalho no menu Iniciar e um desinstalador
Unicode true
Name "Olá Windows"
OutFile "setup-ola.exe"
InstallDir "$PROGRAMFILES\Ola Windows"
RequestExecutionLevel user
Icon "ola.ico"
Section
  SetOutPath "$INSTDIR"
  File "ola.exe"
  WriteUninstaller "$INSTDIR\desinstalar.exe"
  CreateDirectory "$SMPROGRAMS\Ola Windows"
  CreateShortcut "$SMPROGRAMS\Ola Windows\Olá Windows.lnk" "$INSTDIR\ola.exe"
  CreateShortcut "$SMPROGRAMS\Ola Windows\Desinstalar Olá Windows.lnk" "$INSTDIR\desinstalar.exe"
SectionEnd
Section "Uninstall"
  Delete "$INSTDIR\ola.exe"
  Delete "$INSTDIR\desinstalar.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\Ola Windows\*.lnk"
  RMDir "$SMPROGRAMS\Ola Windows"
SectionEnd
