# vaga-api

API RealWorld em Node/Express/Prisma usada no teste DevOps.

## Docker Compose

Subir API e PostgreSQL localmente:

```bash
docker compose up --build
```

Testar:

```bash
curl http://localhost:3000/
```

## Docker

A imagem usa build multi-stage, Node 20 slim, usuario nao-root e Prisma Client gerado no build.

Build local:

```bash
docker build -t ghcr.io/gabslin/vaga-api:local .
```

## CI/CD

O workflow `.github/workflows/ci-cd.yml` roda em pull requests e pushes para `main`.

Em PR:

- instala dependencias com `npm ci`;
- gera Prisma Client;
- roda lint;
- roda testes;
- faz build da aplicacao.

Em push na `main`, tambem publica imagem multi-arch no GHCR:

```text
ghcr.io/gabslin/vaga-api:latest
ghcr.io/gabslin/vaga-api:<sha>
```

O build inclui `linux/arm64` porque o cluster OCI usado na demo roda em ARM.

## Variaveis

```text
DATABASE_URL=postgresql://realworld:realworld@postgres:5432/realworld?schema=public
JWT_SECRET=local-dev-secret
NODE_ENV=production
PORT=3000
```
