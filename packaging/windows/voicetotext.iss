; Windows installer (Inno Setup 6). Built by .github/workflows/release.yml:
;   iscc /DAppVersion=0.2.0 /DDistDir=<folder with voicetotext.exe and Qt> /O<out> voicetotext.iss
; The in-app updater downloads "*-setup.exe" from the GitHub release and runs it with /SILENT:
; it closes the running copy, installs over it and starts the new version ([Run] has no skipifsilent).
; Installs per user (no administrator prompt), so updates also need no prompt.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef DistDir
  #define DistDir "..\..\build\qa-dist"
#endif

[Setup]
AppId={{8F3C2A51-6B7E-4D2A-9C1F-5E0B7A9D4C21}
AppName=Voice to text
AppVersion={#AppVersion}
AppVerName=Voice to text {#AppVersion}
AppPublisher=Muza005
AppPublisherURL=https://github.com/Muza005/Voice-to-text
DefaultDirName={localappdata}\Programs\Voice to text
DefaultGroupName=Voice to text
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputBaseFilename=voicetotext-{#AppVersion}-windows-x64-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\voicetotext.exe
CloseApplications=force
RestartApplications=no

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#DistDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Voice to text"; Filename: "{app}\voicetotext.exe"
Name: "{autodesktop}\Voice to text"; Filename: "{app}\voicetotext.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\voicetotext.exe"; Description: "{cm:LaunchProgram,Voice to text}"; Flags: nowait postinstall
