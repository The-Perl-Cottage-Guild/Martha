[Setup]
AppName=Martha Authenticode Proof
AppVersion=1.0
AppPublisher=Martha CI Test Publisher
DefaultDirName={localappdata}\Martha Authenticode Proof
PrivilegesRequired=lowest
OutputDir=.
OutputBaseFilename=Proof-Setup
SignTool=proof
SignedUninstaller=yes

[Files]
Source: "Example.exe"; DestDir: "{app}"
