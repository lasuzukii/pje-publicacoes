; Instalador Windows do PJe Publicações (Inno Setup 6).
; Compilado pelo GitHub Actions: iscc /DVersao=1.0.0 /DOrigem=<pasta Release> instalador.iss
#ifndef Versao
  #define Versao "1.0.0"
#endif
#ifndef Origem
  #define Origem "..\..\frontend\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6C1C3B5E-7B1F-4C55-9E0B-4A0C2B7D9F11}
AppName=PJe Publicações
AppVersion={#Versao}
AppPublisher=PJe Publicações
DefaultDirName={autopf}\PJe Publicacoes
DefaultGroupName=PJe Publicações
UninstallDisplayIcon={app}\pje_publicacoes.exe
OutputBaseFilename=PJePublicacoes-Setup-{#Versao}
OutputDir=saida
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
WizardStyle=modern

[Languages]
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "atalho"; Description: "Criar atalho na área de trabalho"; Flags: checkedonce

[Files]
Source: "{#Origem}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PJe Publicações"; Filename: "{app}\pje_publicacoes.exe"
Name: "{autodesktop}\PJe Publicações"; Filename: "{app}\pje_publicacoes.exe"; Tasks: atalho

[Run]
Filename: "{app}\pje_publicacoes.exe"; Description: "Abrir o PJe Publicações"; Flags: nowait postinstall skipifsilent
