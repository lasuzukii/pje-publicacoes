; Instalador Windows do Digníssimo Estagiário (Inno Setup 6). Salvo em UTF-8 com BOM.
; Compilado pelo GitHub Actions: iscc /DVersao=1.0.0 /DOrigem=<pasta Release> instalador.iss
#ifndef Versao
  #define Versao "1.0.0"
#endif
#ifndef Exe
  #define Exe "pje_publicacoes.exe"
#endif
#ifndef Origem
  #define Origem "..\..\frontend\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6C1C3B5E-7B1F-4C55-9E0B-4A0C2B7D9F11}
AppName=Digníssimo Estagiário
AppVersion={#Versao}
AppPublisher=Digníssimo Estagiário
DefaultDirName={autopf}\Dignissimo Estagiario
DefaultGroupName=Digníssimo Estagiário
UninstallDisplayIcon={app}\{#Exe}
OutputBaseFilename=DignissimoEstagiario-Setup-{#Versao}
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
Name: "{group}\Digníssimo Estagiário"; Filename: "{app}\{#Exe}"
Name: "{autodesktop}\Digníssimo Estagiário"; Filename: "{app}\{#Exe}"; Tasks: atalho

[Run]
Filename: "{app}\{#Exe}"; Description: "Abrir o Digníssimo Estagiário"; Flags: nowait postinstall skipifsilent
