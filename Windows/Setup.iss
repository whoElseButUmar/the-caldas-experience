[Setup]
AppId=TheCaldasExperience
AppName=The Caldas Experience
AppVersion=2.0.0
AppPublisher=The Caldas Experience
AppPublisherURL=https://github.com/whoElseButUmar/the-caldas-experience
DefaultDirName={localappdata}\Programs\The Caldas Experience
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
UninstallDisplayIcon={app}\Caldas.exe
AppMutex=Local\Caldas.DesktopPets
SetupIconFile=art\caldas.ico
ArchitecturesAllowed=x64compatible
OutputDir=..\.build\windows
OutputBaseFilename=The-Caldas-Experience-Setup-x64
Compression=lzma2
WizardStyle=modern
[Files]
Source: "licenses\*.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\.build\windows\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\.build\windows\Caldas.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"
[Icons]
Name: "{userprograms}\The Caldas Experience"; Filename: "{app}\Caldas.exe"
[Run]
Filename: "{app}\Caldas.exe"; Description: "Meet the pets"; Flags: nowait postinstall skipifsilent
[Registry]
Root: HKCU; Subkey: "Software\The Caldas Experience"; Flags: uninsdeletekey
