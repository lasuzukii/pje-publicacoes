# Digníssimo Estagiário — v1.0 (protótipo)

> Nome do repositório e caminhos do servidor (`pje-publicacoes`, `/opt/pje-app`) mantidos por compatibilidade.

App para advogados acompanharem as comunicações do **Comunica PJe / DJEN**:
resumo diário pela manhã, busca por data e por texto, e um perfil que guarda
tudo o que sai com o nome/OAB do advogado.

- **App** (`frontend/`): Flutter — Windows (.exe), Web, Android e iOS com o mesmo código.
- **Servidor** (`backend/`): Python FastAPI + SQLite, roda no EC2 em São Paulo (a API do PJe só aceita IP do Brasil).
- **Implantação** (`deploy/`): script de instalação do servidor (systemd + nginx).
- **Documentação** (`docs/`): [Arquitetura](docs/ARQUITETURA.md) e [Contrato da API](docs/API.md).
- **Login e backup na AWS**: passo a passo em [docs/LOGIN-AWS.md](docs/LOGIN-AWS.md) (Google ou e-mail pelo Amazon Cognito, contas de escritório, cópia diária no S3).

## Rodar o backend localmente
```bash
cd backend
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
PJE_FONTE=fixtures APP_API_KEY=dev-chave uvicorn app.main:app --reload   # dados de exemplo, sem PJe
pytest
```

## Rodar o app
```bash
cd frontend
flutter pub get
flutter run -d chrome        # ou windows / android / ios
flutter test
```

## Gerar o .exe
O GitHub Actions (`.github/workflows/build.yml`) compila em uma máquina Windows e
publica o `.zip` com o `.exe` nos *Artifacts* da execução e nas *Releases* (tag `v*`).

## Contribuir

Padrão de commits, branches e releases: [CONTRIBUTING.md](CONTRIBUTING.md).
