# platform-3-workflows

Workflow GitHub Actions riusabili condivisi dalle applicazioni personali. Repository **pubblico**.

## Regole

- Richieste non chiare: fermarsi e chiedere prima di lavorare, con una domanda breve e le opzioni.
- Nessuna informazione sull'infrastruttura (host, domini, tunnel, reverse proxy, percorsi, nomi di servizi interni):
  quella sta in `vitalegi/platform-3`, privato. Mai segreti nei file.
- I workflow sono usati da più repository: una modifica incompatibile degli input va concordata e annunciata nelle app
  che li richiamano (oggi: pathfinder, e spesucce con BE-25/FE-28).
- Commenti e documentazione in italiano, messaggi di commit in inglese.
