[Setup]
AppId=MediaBrah
AppName=MediaBrah
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\MediaBrah
PrivilegesRequired=lowest
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0
DisableProgramGroupPage=yes
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\mediabrah.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\MediaBrah"; Filename: "{app}\mediabrah.exe"; WorkingDir: "{app}"
