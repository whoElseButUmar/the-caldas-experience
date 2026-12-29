[Setup]
AppId=TheCaldasExperience
AppName=The Caldas Experience
AppVersion=2.4.0
AppPublisher=The Caldas Experience
AppPublisherURL=https://github.com/whoElseButUmar/the-caldas-experience
DefaultDirName={localappdata}\Programs\The Caldas Experience
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
UninstallDisplayIcon={app}\Caldas.exe
AppMutex=Local\Caldas.DesktopPets
SetupIconFile=art\caldas.ico
#ifdef Arm
ArchitecturesAllowed=arm64
OutputBaseFilename=The-Caldas-Experience-Setup-arm64
#else
ArchitecturesAllowed=x64compatible
OutputBaseFilename=The-Caldas-Experience-Setup-x64
#endif
DisableWelcomePage=no
DisableReadyPage=yes
DisableFinishedPage=no
CloseApplications=no
RestartApplications=no
WizardImageFile=art\welcome.png
WizardSmallImageFile=art\mini.png
OutputDir=..\.build\windows
Compression=lzma2
WizardStyle=modern
[Messages]
WelcomeLabel1=Bring the pets home
WelcomeLabel2=Caldas and Amélia have picked out a sunny window. Finnegan is ready to swim. Ducky has a butter knife.%n%nSetup installs all four pets for your Windows account and adds a Start menu shortcut.%n%nNo account or internet connection needed. Automatic updates are off by default.
FinishedHeadingLabel=The pets are home!
FinishedLabel=Look for the cat near the clock, under the hidden icons arrow. Hold Alt and brush a kitten's cheeks with your pointer.%n%nFor a cozy first nap, choose Together > Naps > Cuddle Up.
ButtonNext=&Install
ClickNext=Choose Install to bring the pets home or Cancel to exit setup.
[Files]
Source: "licenses\*.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "..\.build\windows\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\.build\windows\Caldas.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"
[Icons]
Name: "{userprograms}\The Caldas Experience"; Filename: "{app}\Caldas.exe"
[Run]
Filename: "{app}\Caldas.exe"; Description: "Open The Caldas Experience"; Flags: nowait postinstall skipifsilent
[Registry]
Root: HKCU; Subkey: "Software\The Caldas Experience"; Flags: uninsdeletekey
[Code]
procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if CurPageID = wpWelcome then Confirm := False;
end;
