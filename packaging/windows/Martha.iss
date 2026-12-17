#define MarthaVersion "0.005_46"
#define MarthaArchive "App-Martha-" + MarthaVersion + ".tar.gz"
#define RepoRoot "..\..\"

[Setup]
AppId={{8B34E260-42AC-4026-8C47-A77ACF74126C}
AppName=Martha
AppVersion={#MarthaVersion}
AppPublisher=Perl-Guilds.net
AppPublisherURL=https://perl-guilds.net/
AppSupportURL=https://github.com/The-Perl-Cottage-Guild/Martha/issues
DefaultDirName={localappdata}\Programs\Martha
DisableDirPage=yes
DefaultGroupName=Martha
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
WizardStyle=modern
SetupIconFile={#RepoRoot}share\martha-rose.ico
UninstallDisplayIcon={app}\martha-rose.ico
OutputDir={#RepoRoot}dist
OutputBaseFilename=Martha-Setup-{#MarthaVersion}-x64
VersionInfoVersion=0.0.5.46
Compression=lzma2
SolidCompression=yes

[Files]
Source: "{#RepoRoot}{#MarthaArchive}"; Flags: dontcopy
Source: "install-martha.pl"; Flags: dontcopy
Source: "setup-martha.cmd"; Flags: dontcopy
Source: "launch-martha.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoRoot}share\martha-rose.ico"; DestDir: "{app}"; Flags: ignoreversion

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Icons]
Name: "{group}\Martha"; Filename: "{app}\launch-martha.cmd"; Parameters: """{code:PerlRoot}"""; WorkingDir: "{userdocs}"; IconFilename: "{app}\martha-rose.ico"
Name: "{userdesktop}\Martha"; Filename: "{app}\launch-martha.cmd"; Parameters: """{code:PerlRoot}"""; WorkingDir: "{userdocs}"; IconFilename: "{app}\martha-rose.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\launch-martha.cmd"; Parameters: """{code:PerlRoot}"""; WorkingDir: "{userdocs}"; Description: "Run Martha"; Flags: shellexec nowait postinstall skipifsilent

[Code]
var
  RootPage: TInputDirWizardPage;

function SetEnv(Name, Value: String): Boolean;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';

function PerlRoot(Param: String): String;
begin
  Result := RemoveBackslashUnlessRoot(Trim(RootPage.Values[0]));
end;

function RootProblem: String;
var
  Path: String;
begin
  Path := AddBackslash(PerlRoot(''));
  if (PerlRoot('') = '') or not FileExists(Path + 'portableshell.bat') or
     not FileExists(Path + 'perl\bin\perl.exe') then
    Result := 'Select the extracted Strawberry Portable folder containing portableshell.bat and perl\bin\perl.exe.'
  else if not (FileExists(Path + 'perl\bin\cpanm') or FileExists(Path + 'perl\site\bin\cpanm')) then
    Result := 'The selected portable Perl needs cpanm. Select a portable wxPerl environment with cpanm installed.'
  else
    Result := '';
end;

procedure InitializeWizard;
begin
  RootPage := CreateInputDirPage(wpWelcome, 'Select your portable wxPerl environment',
    'Install Martha into the Strawberry Perl you use to build your applications.',
    'Choose the extracted folder that contains portableshell.bat. Setup uses its Perl and cpanm to install and test Martha. Missing prerequisites may need Internet access.' + #13#10 + #13#10 +
    'Uninstalling this setup removes the shortcuts and launcher. Perl modules stay in your selected environment.',
    False, '');
  RootPage.Add('Portable Strawberry Perl folder:');
  RootPage.Values[0] := ExpandConstant('{param:PERLROOT|' + GetPreviousData('PerlRoot', '') + '}');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Problem: String;
begin
  Result := True;
  if (CurPageID = RootPage.ID) and not WizardSilent then begin
    Problem := RootProblem;
    if Problem <> '' then begin
      MsgBox(Problem, mbError, MB_OK);
      Result := False;
    end;
  end;
end;

procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  SetPreviousData(PreviousDataKey, 'PerlRoot', PerlRoot(''));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  LogDir, InstallLog, TmpDir: String;
  Status: Integer;
  Progress: TOutputMarqueeProgressWizardPage;
begin
  Result := RootProblem;
  if Result <> '' then exit;

  LogDir := ExpandConstant('{localappdata}\Martha\Logs');
  if not ForceDirectories(LogDir) then begin
    Result := 'Cannot create the installation log folder: ' + LogDir;
    exit;
  end;
  InstallLog := AddBackslash(LogDir) + 'setup-' + GetDateTimeString('yyyymmdd-hhnnss-zzz', '-', '-') + '.log';
  Log('Martha cpanm log: ' + InstallLog);
  TmpDir := ExpandConstant('{tmp}');
  ExtractTemporaryFile('{#MarthaArchive}');
  ExtractTemporaryFile('setup-martha.cmd');
  ExtractTemporaryFile('install-martha.pl');
  if not (SetEnv('MARTHA_TARGET', PerlRoot('')) and
      SetEnv('MARTHA_ARCHIVE', AddBackslash(TmpDir) + '{#MarthaArchive}') and
      SetEnv('MARTHA_VERSION', '{#MarthaVersion}') and
      SetEnv('MARTHA_SETUP_CMD', AddBackslash(TmpDir) + 'setup-martha.cmd') and
      SetEnv('MARTHA_SETUP_LOG', InstallLog)) then begin
    Result := 'Could not initialize the installer environment.';
    exit;
  end;
  Progress := CreateOutputMarqueeProgressPage('Installing Martha', 'Running cpanm and checking the installed module.');
  Progress.SetText('Installing into ' + PerlRoot(''), 'Build and test output: ' + InstallLog);
  Progress.Show;
  try
    Progress.Animate;
    if not Exec(ExpandConstant('{cmd}'), '/D /V:OFF /S /C ""%MARTHA_SETUP_CMD%" >"%MARTHA_SETUP_LOG%" 2>&1"',
        TmpDir, SW_HIDE, ewWaitUntilTerminated, Status) then
      Result := 'Could not start the Strawberry installation. Windows error: ' + SysErrorMessage(Status)
    else if Status <> 0 then
      Result := 'Martha could not be installed and verified in the selected environment.' + #13#10 + 'See ' + InstallLog;
  finally
    Progress.Hide;
  end;
end;
