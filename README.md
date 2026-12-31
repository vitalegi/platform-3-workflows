# platform-3-workflows

Workflow GitHub Actions riusabili, condivisi dalle applicazioni personali (pathfinder, spesucce, ...).
Il repository è **pubblico** perché un repository pubblico non può richiamare workflow che stanno in un repository
privato. Non contiene documentazione dell'infrastruttura: quella è in `vitalegi/platform-3` (privato).

| Workflow | Cosa fa |
|---|---|
| [`build-image.yml`](.github/workflows/build-image.yml) | Costruisce un'immagine `linux/arm64`, la scansiona con Trivy (blocca le CRITICAL con correzione) e, se richiesto, la pubblica su GHCR come `ghcr.io/<owner>/<image>:<version>` (mai `latest`) |
| [`bump-version.yml`](.github/workflows/bump-version.yml) | Alza la versione (`pom.xml`, `package.json`), genera l'elenco delle dipendenze, crea commit, tag `vX.Y.Z` e release GitHub e avvia il workflow di rilascio sul tag: come `bump-version.ps1`, ma da Actions, senza PC |
| [`line-endings.yml`](.github/workflows/line-endings.yml) | Controlla le terminazioni di riga del repository chiamante: c'è un `.gitattributes`, nessun file di testo è committato con CRLF (esclusi i file `-text`/`binary`, es. i `.cmd`) e gli script (`*.sh`, `mvnw`) hanno `eol=lf` |

## Uso

```yaml
permissions:
  contents: read
  packages: write

jobs:
  image-be:
    uses: vitalegi/platform-3-workflows/.github/workflows/build-image.yml@main
    with:
      image: spesucce-be
      context: .
      version: ${{ needs.version.outputs.version }}
      push: true
      # build-args: |       # ARG del Dockerfile, uno per riga; mai segreti (restano nei metadati dell'immagine)
      #   NOME=valore
```

Senza `push` (o con `push: false`) l'immagine si costruisce e si scansiona senza pubblicarla: è il controllo da usare
sulle PR che toccano Dockerfile o dipendenze.

### Bump della versione senza PC

Il chiamante è un piccolo workflow con `workflow_dispatch` (Actions → Run workflow, anche dal telefono). La versione
si indica con `version` oppure, lasciandola vuota, si calcola dall'ultimo tag `vX.Y.Z` alzando `patch` (predefinito),
`minor` o `major`:

```yaml
name: Bump version
on:
  workflow_dispatch:
    inputs:
      version:
        description: Nuova versione X.Y.Z (vuota = calcolata dall'ultimo tag)
        required: false
        type: string
      bump:
        description: Numero da alzare se la versione è vuota
        type: choice
        options: [patch, minor, major]
        default: patch
permissions:
  contents: write
  actions: write
jobs:
  bump:
    uses: vitalegi/platform-3-workflows/.github/workflows/bump-version.yml@main
    with:
      version: ${{ inputs.version }}
      bump: ${{ inputs.bump }}
      maven-modules: pathfinder-be   # cartelle separate da spazi, "." per la radice
      npm-modules: pathfinder-fe
```

- Si lancia su `main` e il tag deve essere libero. La versione calcolata è nel riepilogo della run e nel titolo della
  release; non si può precompilare il campo, perché GitHub non accetta valori predefiniti calcolati.
- Un push fatto con il `GITHUB_TOKEN` non fa partire altri workflow (tranne `workflow_dispatch`): il workflow di
  rilascio (`release-workflow`, default `release.yml`) si avvia esplicitamente sul tag.
- Se `main` ha un ruleset che richiede le PR, GitHub Actions deve poterlo aggirare (bypass), altrimenti il push del
  commit fallisce.
- Backend e frontend di un'applicazione stanno nello stesso repository (monorepo) e condividono la versione: si passano
  tutti i loro moduli in `maven-modules` e `npm-modules` e il bump li porta insieme alla stessa versione.

### Controllo delle terminazioni di riga
Un job in più nella CI del repository chiamante, senza input:

```yaml
jobs:
  line-endings:
    uses: vitalegi/platform-3-workflows/.github/workflows/line-endings.yml@main
```

Serve perché con `core.autocrlf=true` (checkout su Windows) uno script scritto con CRLF ha la shebang `#!/bin/sh\r` e il
container fallisce con `exec ...: no such file or directory`, mentre in CI (Linux) non succede mai. La regola standard
(`.gitattributes` con `* text=auto eol=lf`) è descritta in `vitalegi/platform-3`.
