# platform-3-workflows

Workflow GitHub Actions riusabili, condivisi dalle applicazioni personali (pathfinder, spesucce, ...).
Il repository è **pubblico** perché un repository pubblico non può richiamare workflow che stanno in un repository
privato. Non contiene documentazione dell'infrastruttura: quella è in `vitalegi/platform-3` (privato).

| Workflow | Cosa fa |
|---|---|
| [`build-image.yml`](.github/workflows/build-image.yml) | Costruisce un'immagine `linux/arm64`, la scansiona con Trivy (blocca le CRITICAL con correzione) e, se richiesto, la pubblica su GHCR come `ghcr.io/<owner>/<image>:<version>` (mai `latest`) |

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
      # npm-packages: true  # per i frontend che installano i pacchetti @vitalegi da GitHub Packages
      # build-args: |       # ARG del Dockerfile, uno per riga; mai segreti (restano nei metadati dell'immagine)
      #   NOME=valore
```

Senza `push` (o con `push: false`) l'immagine si costruisce e si scansiona senza pubblicarla: è il controllo da usare
sulle PR che toccano Dockerfile o dipendenze.
