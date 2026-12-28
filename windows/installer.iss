; Makes one file that installs Yapyrus for you alone, without needing an administrator.
[Setup]
AppId={{6B0E9A55-0C7F-4C0B-9A52-59415059A501}
AppName=Yapyrus
AppVersion=1.0
AppPublisher=Yapyrus contributors
AppPublisherURL=https://github.com/adamkhandia123-jpg/yapyrus
AppSupportURL=https://github.com/adamkhandia123-jpg/yapyrus/issues
DefaultDirName={localappdata}\Programs\Yapyrus
PrivilegesRequired=lowest
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=out
OutputBaseFilename=Yapyrus-Setup
SetupIconFile=App\Assets\Yapyrus.ico
UninstallDisplayIcon={app}\Yapyrus.exe
WizardStyle=modern
Compression=lzma2/fast
CloseApplications=yes
AppMutex=Yapyrus.Only

[Files]
Source: "out\Yapyrus\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Yapyrus"; Filename: "{app}\Yapyrus.exe"

[Run]
Filename: "{app}\Yapyrus.exe"; Description: "Open Yapyrus"; Flags: nowait postinstall

[Registry]
; Only removes it. The app adds it, if you ask it to open when you sign in.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "Yapyrus"; Flags: uninsdeletevalue dontcreatekey
