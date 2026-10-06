; Inno Setup script for Café POS (Windows desktop app).
;
; How to build the installer:
;   1. flutter build windows --release        (run from the project root;
;      the folder path must not contain '&' or other special characters)
;   2. Open this file with Inno Setup Compiler and click Build,
;      or run from the command line:
;        ISCC.exe installer\cafe_pos_installer.iss
;
; The script expects the release build to already exist at:
;   build\windows\x64\runner\Release
; relative to this .iss file's parent folder (the project root).
; Override with /DSourceDir="path\to\Release" if building from elsewhere.

#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif

#define MyAppName "caffe & resturant"
#define MyAppVersion "1.1.0"
#define MyAppPublisher "caffe & resturant"
#define MyAppExeName "cafe_pos.exe"

[Setup]
AppId={{B6C9D6B0-6E6B-4B2E-9B0F-CAFEB05001EE}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputBaseFilename=CaffeResturant-Setup
OutputDir=output
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\app_logo.ico
ChangesAssociations=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs
Source: "..\windows\runner\resources\app_icon.ico"; DestDir: "{app}"; DestName: "app_logo.ico"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\app_logo.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\app_logo.ico"; Tasks: desktopicon

[Run]
Filename: "{sys}\ie4uinit.exe"; Parameters: "-show"; Flags: runhidden waituntilterminated
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
