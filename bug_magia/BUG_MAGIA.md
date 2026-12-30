# Bug di MAGIA: cosa sono, perché esistono, come si correggono

Base: ramo `lb/memoryMap`, MAGIA `eea7103`, magia-sdk `4481d3f3`. Il ramo pubblicato non è stato toccato: qui ci sono solo patch,
test, immagini e questo documento.

## In breve

- **65 bug corretti**: 29 critici, 20 maggiori, 16 minori. 61 sono provati con un test che fallisce prima e passa dopo, 4 sono ragionati (due di solo lint)
- **62 sono anche nel tile di base**, quindi in `main`, che usa le stesse revisioni degli IP. MAGIA BE li ha se parte dalle stesse revisioni: non è stato aperto. Gli altri 3 sono nel debug, che è nuovo
- **Dove sono:** 22 nello Spatz e nel suo core scalare, 14 in RedMulE e nel suo controllore, 6 nel core di controllo, 23 nel resto (rete, iDMA, FractalSync, Event Unit, debug, adattatori)
- **12 patch**, una per modulo git, in `patch/`
- **Da decidere con te:** 12 punti nella sezione 8. I più urgenti sono D2 (due multicast che si incrociano bloccano la rete) e D3 (somma sbagliata su tutta la mesh)

## 1. Come leggere questo documento

Ogni bug ha una scheda con sei voci: cosa succede, perché, quando capita, correzione, prova, dove si trova.

**Stato di un bug**

- **PROVATO**: un testbench piccolo fallisce sull'RTL originale e passa con la patch. Il comando per rifarlo è nella scheda
- **RAGIONATO**: il difetto si vede leggendo il codice, ma nessuna simulazione lo mostra
- **SOSPETTO**: sembra un difetto, non è dimostrato. Sta a parte, nella sezione 9, e non ha patch

**Gravità**

- **critico**: blocca il chip o rovina dati con software normale
- **maggiore**: dato sbagliato o blocco, ma serve una situazione precisa
- **minore**: effetto limitato, o visibile solo in casi rari

**Tile di base**: "sì" vuol dire che il bug è anche nel tile di calcolo semplice, quello di `main`, e non solo nei blocchi
nuovi di `lb/memoryMap`.

**Rifare una prova.** Le prove sono in `test/<area>/<nome>/run.sh` e girano su Slurm. Leggono i sorgenti da due cartelle, che vanno preparate prima:

- `$BUGHUNT`: `all`, `magia`, `noc`, `infra` e `compute` sono copie di MAGIA con i checkout di Bender in `.bender`; `out` è la cartella `test` di questo ramo
- `$MMAP`: `scripts/env.sh` carica Verilator e la toolchain di Spatz, `lint/synth.f` è la lista dei sorgenti di `magia_tile` scritta da `bender script flist-plus`

```bash
cd $BUGHUNT/all && source scripts/verilator-chips-it.sh
srun -n 1 --cpus-per-task=4 --mem=8G --time=0:30:00 bash $BUGHUNT/out/<area>/<nome>/run.sh OLD   # deve fallire
srun -n 1 --cpus-per-task=4 --mem=8G --time=0:30:00 bash $BUGHUNT/out/<area>/<nome>/run.sh NEW   # deve passare
```

**Immagini.** Sono schermate di Virgil sulla forma d'onda della prova. La linea verticale è l'istante indicato, la nota arancione dice
cosa guardare. "Prima" è l'RTL originale, "dopo" quello con la patch.

## 2. Le patch e come si applicano

Una patch per ogni modulo git, in `patch/`. Ognuna si applica alla revisione che MAGIA usa oggi.

| Patch | Modulo | Contiene |
|---|---|---|
| `magia.patch` | MAGIA | M1, M2, M5, M7, NOC-6, I4, opzione di Verilator |
| `obi.patch` | obi | M3, M4, SN7 |
| `floo_noc.patch` | floo_noc | NOC-1, NOC-2, NOC-3, NOC-4 |
| `idma.patch` | iDMA | NOC-5 |
| `axi_obi.patch` | axi_obi | NOC-7 |
| `fractal_sync.patch` | fractal_sync | I5, I6, I7, I8 |
| `riscv-dbg.patch` | riscv-dbg | I1, I2, I3 |
| `event_unit_flex.patch` | event_unit_flex | I9 |
| `spatz.patch` | spatz | SP1-SP15, SN1-SN6, SN8 |
| `cv32e40px.patch` | cv32e40px | CV1, CV2, CR1-CR4 |
| `redmule.patch` | redmule | RM1-RM12 |
| `hwpe-ctrl.patch` | hwpe-ctrl | HC1, HC2 |

```bash
cd MAGIA_devel
git apply bug_magia/patch/magia.patch
# Per ogni IP, nella cartella che Bender usa davvero
for m in obi floo_noc idma axi_obi fractal_sync riscv-dbg event_unit_flex spatz cv32e40px redmule hwpe-ctrl; do
  git -C "$(bender path $m)" apply "$PWD/bug_magia/patch/$m.patch"
done
```

- **Le patch vanno applicate insieme.** In particolare `obi.patch` senza `magia.patch` fa fallire alcune `sc.w` dello Spatz, perché M2 è ancora presente
- Bender lascia stare i checkout modificati, quindi le patch restano finché non si fa pulizia. La soluzione definitiva è portarle nei repository degli IP
- **iDMA:** la patch cambia il modello. L'RTL va rigenerato con `make -C "$(bender path idma)" idma_hw_all IDMA_ADD_IDS=rw_axi_rw_obi`; i
  target hardware di MAGIA lo fanno da soli
- **Verilator:** con NOC-4 la versione 5.052 si ferma con un errore interno ("Replacing DfgVertex with itself"). È un difetto del suo
  ottimizzatore, non dell'RTL: otto modi equivalenti di scrivere la correzione danno lo stesso errore. `magia.patch` aggiunge
  `-fno-dfg-scoped` a `verilator/verilator.mk`

## 3. Elenco dei bug corretti

| Id | Dove | Gravità | Cosa succede | Stato | Tile di base |
|---|---|---|---|---|---|
| M1 | porta scalare Spatz | critico | risposta persa, dati spostati o blocco | PROVATO | sì |
| NOC-1 | router | critico | una barriera spezza le scritture normali | PROVATO | sì |
| NOC-2 | router | critico | riduzioni di riga e colonna bloccate | PROVATO | sì |
| I6 | FractalSync | critico con I7 | direzioni vecchie riusate: le barriere su mesh 8x8 si bloccano | PROVATO | sì |
| I7 | FractalSync | critico con I6 | tabella troppo piccola: barriera persa | PROVATO | sì |
| SP1-SP12 | Spatz | critico | codice vettoriale normale: dati sbagliati o blocchi (12 bug) | PROVATO | sì |
| SP14 | Spatz | critico | virgola mobile scalare FP16 sbagliata | PROVATO | sì |
| SN1 | Snitch e Spatz | critico | lettura vettoriale prima della scrittura scalare: dato vecchio | PROVATO | sì |
| SN3 | Snitch | critico | interruzione persa: lo Spatz non esegue più task | PROVATO | sì |
| SN4 | Snitch | critico | `-1 / 1` = 0 | PROVATO | sì |
| RM2 | RedMulE | critico | righe inesistenti di W nel calcolo: NaN | PROVATO | sì |
| RM3 | RedMulE | critico | min e max sbagliati con N non multiplo di 8 | PROVATO | sì |
| RM4 | RedMulE | critico | FP8 sbagliato con dimensioni dispari | PROVATO | sì |
| RM5 | RedMulE | critico | fine annunciata prima delle ultime scritture | PROVATO | sì |
| RM6 | RedMulE | critico | Y ignorato in parte del risultato | PROVATO | sì |
| RM7 | RedMulE | critico | risultato che dipende dal lavoro precedente | PROVATO | sì |
| RM8 | RedMulE | critico | elementi vecchi di X usati nel calcolo | PROVATO | sì |
| RM9 | RedMulE | critico ma raro | blocco scritto due volte, poi blocco del lavoro dopo | PROVATO | sì |
| M2 | `lr.w` Spatz | maggiore | la lettura scrive 0 | PROVATO | sì |
| M3 | `sc.w` Spatz | maggiore | esito sbagliato | PROVATO | sì |
| M4 | `sc.w` | maggiore | riesce anche se un altro ha scritto | PROVATO | sì |
| M7 | solo `SPATZ_RVD=1` | maggiore | metà sbagliata del dato | PROVATO | sì |
| NOC-4 | interfaccia di rete | maggiore | risposta del multicast scambiata | PROVATO | sì |
| NOC-5 | iDMA | maggiore | lunghezza zero: fine annunciata prima del tempo | PROVATO | sì |
| NOC-6 | software iDMA | maggiore | l'iDMA resta in multicast | RAGIONATO | sì |
| I1 | debug | maggiore | il core non riparte | PROVATO | no |
| I4 | clock Spatz | maggiore | lo Spatz non riparte più | PROVATO sul blocco | sì |
| I5 | FractalSync | maggiore | barriere mescolate: uscita anticipata o blocco | PROVATO | sì |
| SP13 | Spatz | maggiore | restringimento a 8 bit: maschera ignorata | PROVATO | sì |
| SP15 | Spatz | maggiore | istruzioni non supportate accettate in silenzio | PROVATO | sì |
| CV2 | core di controllo e cluster | maggiore | passo del debugger su un'attesa: evento perso | PROVATO | sì |
| SN2 | Snitch | maggiore | CSR scritto più volte | PROVATO | sì |
| SN6 | Snitch | maggiore | `fence` non aspetta i vettori | PROVATO | sì |
| SN7 | IP `obi` | maggiore | atomica finita prima della scrittura | PROVATO | sì |
| CR2 | core di controllo e cluster | maggiore | ciclo hardware infinito se finisce con un'attesa | PROVATO | sì |
| RM10 | RedMulE | maggiore | STATUS libero subito dopo il via | PROVATO | sì |
| HC1 | IP `hwpe-ctrl` | maggiore | leggere un comando lo esegue | PROVATO | sì |
| HC2 | IP `hwpe-ctrl` | maggiore | dopo SOFT_CLEAR = 1 nessun lavoro parte più | PROVATO | sì |
| M5 | boot ROM Spatz | minore | parola precedente nella raffica | PROVATO | sì |
| NOC-3 | router | minore | errore di indirizzo nascosto | PROVATO | sì |
| NOC-7 | ponte OBI-AXI | minore | solo lint | RAGIONATO | sì |
| I2 | debug | minore | conferma di reset al core sbagliato | PROVATO | no |
| I3 | debug | minore | comandi dopo un errore | PROVATO | no |
| I8 | FractalSync | minore | errore falso | PROVATO | sì |
| I9 | Event Unit | minore | cancellazione persa | PROVATO | sì |
| CV1 | core di controllo e cluster | minore | causa di arresto sbagliata | PROVATO | sì |
| RM1 | RedMulE | minore | indice fuori dal vettore, solo RTL | RAGIONATO | sì |
| SN5 | Spatz | minore | risposta ritirata | PROVATO | sì |
| SN8 | Snitch | minore | flag FP in ritardo | PROVATO | sì |
| CR1 | core di controllo e cluster | minore | flag FP16 in ritardo | PROVATO | sì |
| CR3 | core di controllo e cluster | minore | ciclo hardware con contatore 0 | PROVATO | sì |
| CR4 | core di controllo e cluster | minore | passo singolo esce dal ciclo | PROVATO | sì |
| RM11 | RedMulE | minore | lettura da una FIFO vuota, solo asserzione | PROVATO | sì |
| RM12 | RedMulE | minore | solo lint | RAGIONATO | sì |

I problemi che chiedono una scelta tua sono nella sezione 8: due di questi, il blocco dei multicast e la somma sbagliata sulla mesh, sono
provati e gravi quanto quelli della tabella.

### Verifiche con tutte le patch applicate insieme

| Controllo | Simulatore o strumento | Risultato |
|---|---|---|
| Regressione del tile | Verilator | 26 su 26 |
| Regressione del tile | Questa | 26 su 26 |
| Regressione della mesh | Verilator | 42 su 42 |
| Test dell'SDK sulla mesh 4x4 | Verilator | 25 su 26, vedi sotto |
| Banchi dei singoli blocchi: Spatz, cv32e40px, RedMulE, debug | Verilator | passano |
| Programmi casuali per Snitch, il core scalare dello Spatz | Verilator | 0 errori su circa 33.000 |
| Lint di tile e mesh | Verilator | 0 errori |
| Lint del tile | SpyGlass | 193 messaggi di errore, erano 194 senza patch: nessun tipo di errore nuovo |

- **Il test SDK che non passa è `onnx_gemm`.** Su ogni tile 19 valori su 4096 superano la tolleranza, sempre gli stessi. Un modello numpy in FP16, con
  le stesse operazioni, ne dà altrettanti: è la tolleranza del test a essere troppo stretta per valori vicini a zero. Senza le patch erano sbagliati tutti i 4096
- `onnx_gemm`, `onnx_layernorm` e `onnx_instancenorm` sono disattivati nell'SDK pubblicato. Per questa prova sono stati attivati in una copia di lavoro
- **I 193 errori di SpyGlass** erano già nel codice di partenza e non sono stati corretti. `redmule_scheduler`, che prima SpyGlass non riusciva a
  sintetizzare e quindi saltava, ora viene controllato
- **Mesh e SDK** sono stati eseguiti prima di un ultimo ritocco: in `snitch.sv` una dichiarazione è stata spostata più in alto, senza cambiare la logica. Dopo
  il ritocco sono stati ripetuti tile, programmi casuali e lint

## 4. Bug nell'RTL di MAGIA e nell'IP OBI

### M1. Lo Spatz perde una risposta della porta scalare
**Critico, PROVATO. Tile di base: sì.** File: `hw/tile/converters/reqrsp2obi.sv:84`, `hw/tile/converters/reqrsp64_to_obi32.sv:103`. Patch: `magia.patch`

- **Cosa succede.** Lo Spatz riceve il dato di un altro accesso, oppure aspetta per sempre
- **Perché.** Su OBI la risposta (`rvalid`) dura un ciclo solo e nessuno la può fermare. Il convertitore la passa allo Spatz come `p_valid`
  e ignora `p_ready`. Se in quel ciclo lo Spatz non è pronto, la risposta sparisce. Da lì in poi ogni risposta è spostata di un posto
- **Quando.** Lo Spatz ha un accesso alla L1 ancora aperto, e arriva prima la risposta di un accesso successivo alla L2, a un altro tile o a un
  registro. Le risposte vanno date in ordine, quindi la seconda deve aspettare, ma nessuno la conserva
- **Correzione.** Una FIFO di 4 risposte, tante quante lo Spatz ne può avere aperte: non si può riempire, e un'asserzione lo controlla. Nessun
  ciclo in più. Costo: circa 132 flip-flop
- **Prova.** `magia/tb_spatz_rsp`: 400 accessi casuali con il vero `reqrsp_demux`, a 32 e 64 bit. Prima: dati sbagliati, poi blocco. Dopo: tutto giusto

Segnali: `q_valid/q_ready` richiesta, `rvalid` risposta OBI, `p_valid/p_ready` risposta verso lo Spatz.

| Prima, 195 ns | Dopo, 205 ns |
|---|---|
| ![M1 prima](img/M1_prima.png) | ![M1 dopo](img/M1_dopo.png) |

### M2. `lr.w` dello Spatz scrive in memoria invece di leggere
**Maggiore, PROVATO. Tile di base: sì.** File: `hw/tile/converters/tcdm2obi.sv:69`. Patch: `magia.patch`

- **Cosa succede.** Una `lr.w` sulla L1 del proprio tile mette 0 nella parola e restituisce un valore senza senso
- **Perché.** Il convertitore considera ogni operazione atomica una scrittura. Per `lr.w`, che è una lettura, è falso. Gli altri due
  convertitori hanno già l'eccezione, qui era stata dimenticata
- **Quando.** Ogni `lr.w` dello Spatz sulla sua L1. Oggi nessun codice Spatz nel repository la usa; i lock di `amo_utils.h` sì, se compilati per
  lo Spatz
- **Correzione.** `lr.w` esclusa dalle scritture. Nessun effetto collaterale
- **Prova.** `magia/tb_lr`

| Prima, 105 ns | Dopo, 105 ns |
|---|---|
| ![M2 prima](img/M2_prima.png) | ![M2 dopo](img/M2_dopo.png) |

### M3. `sc.w` dello Spatz non dice se è riuscita
**Maggiore, PROVATO. Tile di base: sì.** File: IP `obi`, `src/obi_atop_resolver.sv:222`. Patch: `obi.patch`

- **Cosa succede.** `sc.w` deve restituire 0 (riuscita) o 1 (fallita). Restituisce invece il contenuto della memoria
- **Perché.** Il risolutore delle atomiche tiene l'esito per un ciclo solo. Sulla strada dello Spatz c'è un registro in più, la risposta arriva
  più tardi e l'esito è già sparito
- **Quando.** Ogni `sc.w` dello Spatz sulla sua L1. Il core di controllo usa un'altra strada, senza quel registro, ed è a posto
- **Correzione.** L'esito resta memorizzato fino alla richiesta successiva. Nessun costo
- **Prova.** `magia/tb_sc`: prima `sc.w` restituisce `cafe0001`, dopo 0 o 1

| Prima, 195 ns | Dopo, 195 ns |
|---|---|
| ![M3 prima](img/M3_prima.png) | ![M3 dopo](img/M3_dopo.png) |

### M4. `sc.w` riesce anche se un altro core ha scritto nel frattempo
**Maggiore, PROVATO. Tile di base: sì.** File: IP `obi`, `src/obi_atop_resolver.sv:256`. Patch: `obi.patch`

- **Cosa succede.** Il core A fa `lr.w`, il core B scrive la stessa parola, A fa `sc.w`: dovrebbe fallire, invece riesce e cancella il valore di B
- **Perché.** La prenotazione cade solo se scrive un richiedente con un identificativo diverso, ma MAGIA dà a tutti l'identificativo 0
- **Quando.** `amo_unlock` di `amo_utils.h` (lock MCS): si perde lo scambio del tile che si sta mettendo in coda. Quel tile non viene mai
  svegliato e il lock resta bloccato
- **Correzione.** Ogni scrittura o atomica sulla parola prenotata fa cadere la prenotazione, chiunque la faccia, anche se scrive un solo byte
- **Effetto collaterale.** Se un core scrive lui stesso nella parola tra `lr.w` e `sc.w`, ora la `sc.w` fallisce. Lo standard RISC-V lo permette
- **Prova.** `magia/tb_lrsc`, e `noc/tb_lrsc_store` per le scritture che arrivano da altri tile
- **Cosa resta aperto.** La decisione D5 della sezione 8

| Prima, 195 ns | Dopo, 195 ns |
|---|---|
| ![M4 prima](img/M4_prima.png) | ![M4 dopo](img/M4_dopo.png) |

### M5. La boot ROM dello Spatz restituisce la parola precedente
**Minore oggi, maggiore se la ROM cambia. PROVATO. Tile di base: sì.** File: `hw/tile/magia_isle.sv:1829`. Patch: `magia.patch`

- **Cosa succede.** In una lettura a raffica la parola k contiene il dato della parola k-1. La cache istruzioni riceve `w0 w0 w1 w2` invece di
  `w0 w1 w2 w3`
- **Perché.** Il segnale "pronto" è "valido" in ritardo di un ciclo. Alla richiesta successiva è ancora alto, mentre la ROM mostra il dato vecchio
- **Perché nessuno se n'è accorto.** La prima istruzione è una `lui`, che si può eseguire due volte senza danno. Con una ROM diversa lo Spatz
  non partirebbe
- **Correzione.** "Pronto" sale solo se nel ciclo prima era basso. Un ciclo in più per parola, solo all'avvio
- **Prova.** `magia/tb_bootrom`: prima 145 parole sbagliate, dopo nessuna

| Prima, 81 ns | Dopo, 81 ns |
|---|---|
| ![M5 prima](img/M5_prima.png) | ![M5 dopo](img/M5_dopo.png) |

### M7. Metà sbagliata del dato con `SPATZ_RVD=1`
**Maggiore in quella configurazione, che non è quella di default. PROVATO.** File: `hw/tile/converters/reqrsp64_to_obi32.sv:115`. Patch: `magia.patch`

- **Cosa succede.** Con due richieste aperte, il dato a 32 bit finisce nella metà sbagliata della parola a 64
- **Perché.** Un solo registro ricorda quale metà era richiesta, e la seconda richiesta lo sovrascrive
- **Correzione.** Una FIFO con la metà di ogni richiesta
- **Prova.** L'istanza a 64 bit di `magia/tb_spatz_rsp`
- **Resta aperto, RAGIONATO.** Un accesso di 8 byte (`fld`, `fsd`) verso la L2 o un registro trasferisce solo la parola alta. Prima di usare
  `SPATZ_RVD=1` va risolto

## 5. Bug nella rete e nell'iDMA

### NOC-1. Una barriera sulla rete spezza le scritture normali
**Critico, PROVATO. Tile di base: sì.** File: IP `floo_noc`, `hw/floo_output_arbiter.sv:124`. Patch: `floo_noc.patch`

- **Cosa succede.** Una scrittura viaggia in due pezzi, indirizzo e dato. Un pezzo di barriera si infila in mezzo. A destinazione il dato viene
  unito all'indirizzo sbagliato
- **Perché.** Le due sorgenti dell'uscita (barriere e traffico normale) si alternano pezzo per pezzo. Solo il traffico normale tiene l'uscita
  fino alla fine del pacchetto
- **Quando.** Una barriera di riga o di colonna fatta con le collettive, mentre un altro tile scrive attraverso lo stesso router. Con una
  barriera su tutta la mesh non capita
- **Correzione.** Chi ha mandato un pezzo non finale tiene l'uscita fino al pezzo finale. Due flip-flop per uscita, nessun ritardo
- **Prova.** `noc/tb_red_wormhole`: prima 3785 errori su 4000 pacchetti, dopo nessuno. L'effetto sulla memoria del tile che riceve è ragionato

| Prima, 105 ns | Dopo, 105 ns |
|---|---|
| ![NOC-1 prima](img/NOC1_prima.png) | ![NOC-1 dopo](img/NOC1_dopo.png) |

### NOC-2. Riduzione di riga e di colonna si bloccano a vicenda
**Critico, PROVATO. Tile di base: sì.** File: IP `floo_noc`, `hw/floo_reduction_unit.sv:102`. Patch: `floo_noc.patch`

- **Cosa succede.** Se nello stesso router si incontrano una riduzione di riga e una di colonna, si fermano entrambe per sempre
- **Perché.** L'unità sceglie il primo ingresso con un dato, anche se a quella riduzione manca ancora l'altro operando. Quell'operando sta in
  coda dietro la riduzione completa, che però non viene mai scelta
- **Quando.** Un tile fa la riduzione di riga e poi quella di colonna, e il vicino a nord ha già mandato la sua colonna. L'ordine inverso,
  quello di `narrow_reduce_mesh.c`, funziona solo grazie alla posizione delle porte
- **Correzione.** Si sceglie il primo ingresso la cui riduzione ha tutti gli operandi. C'è più logica davanti alla ALU: da controllare in sintesi
- **Prova.** `noc/tb_red_order`: prima 0 somme su 400, dopo 400 su 400

| Prima, 85 ns | Dopo, 85 ns |
|---|---|
| ![NOC-2 prima](img/NOC2_prima.png) | ![NOC-2 dopo](img/NOC2_dopo.png) |

### NOC-3. Un errore di indirizzo sparisce nella risposta di un multicast
**Minore, PROVATO. Tile di base: sì.** File: IP `floo_noc`, `hw/floo_reduction_arbiter.sv:125`. Patch: `floo_noc.patch`

- **Cosa succede.** Un tile risponde con errore, chi ha scritto riceve "tutto bene"
- **Perché.** Unendo le risposte si cerca solo un tipo di errore (`SLVERR`). MAGIA rifiuta gli accessi con l'altro (`DECERR`)
- **Quando.** Una scrittura multicast raggiunge un tile spento o un indirizzo che non esiste
- **Correzione.** Valgono entrambi i tipi di errore. Nessun effetto collaterale
- **Prova.** `noc/tb_collectb_decerr`. Il codice di risposta è nei bit alti di `payload`

| Prima, 230 ns | Dopo, 230 ns |
|---|---|
| ![NOC-3 prima](img/NOC3_prima.png) | ![NOC-3 dopo](img/NOC3_dopo.png) |

### NOC-4. La risposta di un multicast si confonde con quella della scrittura dopo
**Maggiore, PROVATO che le due sono aperte insieme; lo scambio in sé è ragionato. Tile di base: sì.** File: IP `floo_noc`, `hw/floo_nw_chimney.sv:806`. Patch: `floo_noc.patch`

- **Cosa succede.** L'iDMA dichiara finito il multicast mentre alcuni tile stanno ancora ricevendo i dati
- **Perché.** Le risposte con lo stesso identificativo devono arrivare in ordine. L'interfaccia di rete lo garantisce guardando solo la
  destinazione, e un multicast ha la stessa destinazione di una scrittura normale verso il suo tile di base
- **Quando.** `collective()` e subito dopo una scrittura iDMA normale verso quel tile
- **Correzione.** Si confrontano destinazione e maschera del multicast. La seconda scrittura aspetta la prima solo se i destinatari cambiano
- **Prova.** `noc/tb_mcast_b_order`

| Prima, 125 ns | Dopo, 695 ns |
|---|---|
| ![NOC-4 prima](img/NOC4_prima.png) | ![NOC-4 dopo](img/NOC4_dopo.png) |

### NOC-5. Un trasferimento iDMA di lunghezza zero falsa la fine degli altri
**Maggiore, PROVATO. Tile di base: sì.** File: IP `iDMA`, `src/backend/tpl/idma_backend.sv.tpl:396`. Patch: `idma.patch`

- **Cosa succede.** Il contatore dei trasferimenti finiti va avanti prima del tempo: il software legge dati non ancora arrivati
- **Perché.** Un trasferimento vuoto riceve subito risposta, senza aspettare quelli davanti. Se è 2D o 3D ne riceve una per ogni ripetizione
- **Quando.** Una lunghezza 0 in coda, per esempio l'ultimo pezzo vuoto di un ciclo a blocchi
- **Correzione.** Il trasferimento vuoto aspetta il suo turno e risponde una volta sola
- **Prova.** `noc/tb_idma_zero`: prima 1114 errori, dopo nessuno, su 400 trasferimenti casuali per direzione
- **Attenzione.** La patch cambia il modello da cui si genera l'RTL: vedi la sezione 2

| Prima, 305 ns | Dopo, 305 ns |
|---|---|
| ![NOC-5 prima](img/NOC5_prima.png) | ![NOC-5 dopo](img/NOC5_dopo.png) |

### NOC-6. `collective()` lascia l'iDMA in modalità multicast
**Maggiore, RAGIONATO. Tile di base: sì.** File: `sw/utils/idma_mm_utils.h:260`. Patch: `magia.patch` (software)

- **Cosa succede.** Dopo una `collective()` anche i trasferimenti iDMA normali vanno a più tile
- **Perché.** Maschera e operazione restano scritte nei registri, e nessun'altra funzione le azzera
- **Correzione.** Le funzioni dei trasferimenti normali azzerano entrambe
- **Nell'SDK** è lo stesso, ma è una scelta documentata: dopo `idma_collective_1d()` bisogna chiamare `idma_mm_collective_clean(1)` prima di un
  trasferimento normale. Non c'è patch

### NOC-7. Intervalli `[-1:0]` nel ponte da OBI ad AXI
**Minore, RAGIONATO, solo pulizia dell'RTL.** File: IP `axi_obi`, `src/obi_to_axi.sv:54` e `:309`. Patch: `axi_obi.patch`

- Con larghezze uguali il selettore diventa `[-1:0]`: nessun effetto sul funzionamento, ma il lint lo segnala come errore. Ora usa
  `cf_math_pkg::idx_width`

## 6. Bug in sincronizzazione, clock e debug

### I1. Il debugger non riesce a far ripartire un core
**Maggiore, PROVATO. Tile di base: no, il debug è nuovo.** File: IP `riscv-dbg`, `src/dm_csrs.sv:547`, `src/dm_mem.sv:242`. Patch: `riscv-dbg.patch`

- **Cosa succede.** Il core resta fermo, ma il debugger legge che è ripartito
- **Perché.** Se una sola scrittura sceglie il core e chiede la ripartenza, la vecchia conferma viene cancellata al core scelto prima. Quella
  del core nuovo resta alta e spegne subito la richiesta
- **Quando.** Dalla seconda ripartenza di un core in poi. Oggi si evita con due scritture separate, come dice il README
- **Correzione.** Si cancella la conferma del core scelto dalla scrittura stessa, e solo la sua conferma chiude la richiesta
- **Prova.** `infra/tb_dbg_resume`, modulo di debug con 12 core come in MAGIA. `n_resume[0]` conta le ripartenze del core 0

| Prima, 49,625 µs | Dopo, 49,625 µs |
|---|---|
| ![I1 prima](img/I1_prima.png) | ![I1 dopo](img/I1_dopo.png) |

### I2. La conferma di reset va al core sbagliato
**Minore, PROVATO. Tile di base: no.** File: `src/dm_csrs.sv:389`. Patch: `riscv-dbg.patch`

- Stessa causa di I1: `ackhavereset` agisce sul core scelto prima e non su quello scelto dalla scrittura. Stessa prova, `infra/tb_dbg_resume`

### I3. I comandi di debug partono anche dopo un errore
**Minore, PROVATO. Tile di base: no.** File: `src/dm_csrs.sv`. Patch: `riscv-dbg.patch`

- **Cosa succede.** Dopo un comando fallito i successivi vengono eseguiti lo stesso. La specifica di debug 0.13 lo vieta
- **Quando.** Un debugger che manda più comandi e controlla l'errore solo alla fine
- **Correzione.** Nessun comando finché l'errore non è stato cancellato, come chiede la specifica. Stessa prova di I1

### I4. Spegnere il clock dello Spatz lo blocca per sempre
**Maggiore, PROVATO sul blocco, non riprodotto sul tile intero. Tile di base: sì.** File: `hw/tile/magia_isle.sv:1666`. Patch: `magia.patch`

- **Cosa succede.** Dopo `spatz_clk_dis()` e una nuova accensione lo Spatz non legge più istruzioni. Lo sblocca solo il reset del tile
- **Perché.** Il clock si ferma subito, anche con letture ancora aperte. Le risposte arrivano, vengono accettate, ma i registri fermi non le vedono
- **Quando.** Il clock viene spento poco dopo l'evento di fine lavoro. Dopo quell'evento lo Spatz esegue ancora qualche istruzione, spesso non
  ancora in cache. I test di oggi spengono il clock alla fine e non lo riaccendono, quindi non lo vedono
- **Correzione.** Il clock resta acceso finché gli accessi già aperti non hanno avuto risposta. Un contatore da 4 bit
- **Effetto collaterale.** Il percorso di abilitazione del clock è più lungo: da controllare in sintesi
- **Prova.** `infra/tb_spatz_clk`, con la vera cache: prima si blocca alla prima fermata, dopo ne regge 300
- **Sul tile intero non si è visto.** Un test con il software vero spegne il clock subito dopo ogni lavoro, con 13 ritardi diversi da 0 a 60
  istruzioni: senza la correzione passa sempre. Serve quindi una lettura in ritardo proprio in quel momento, per esempio con la L2 occupata.
  La correzione resta consigliata perché il blocco si risolve solo con un reset. Test: `test/magia/clock_stop_spatz_test.c`
- **Non coperto.** Gli accessi alla L1 fatti dalle porte vettoriali: finiscono prima dell'evento di fine se il programma li aspetta

| Prima, 576 ns | Dopo, 576 ns |
|---|---|
| ![I4 prima](img/I4_prima.png) | ![I4 dopo](img/I4_dopo.png) |

### Le barriere di FractalSync: I5, I6 e I7 insieme

Tre difetti diversi dello stesso IP portano allo stesso effetto: un tile esce prima degli altri da una barriera, oppure la barriera non finisce.

- **Mesh 8x8:** con le normali funzioni di `fsync_mm_api.h` l'RTL originale si blocca con **20 semi casuali su 20**. Con le patch passano tutti e 20
- **Mesh 4x4:** con le stesse funzioni non capita mai, ed è il motivo per cui i test di oggi non lo vedono. Capita con le barriere scelte
  liberamente (`fsync_mm(id, aggregate)`)
- **Causa del blocco 8x8:** I6 e I7 insieme. Senza la correzione di uno solo dei due non si blocca; senza entrambe si blocca allo stesso ciclo
  dell'originale (3440). Servono quindi tutte e due

**Prova comune.** `infra/tb_fsync_tree`: barriere casuali ma corrette sull'albero vero, confrontate con un modello. Per una mesh 8x8 si aggiunge `8` alla
fine del comando. Per le immagini "prima" è stata tolta una correzione alla volta, così si vede il singolo difetto; "dopo" ha le stesse barriere
con tutte le correzioni.

### I5. Due barriere diverse vengono unite
**Maggiore, PROVATO. Tile di base: sì.** File: IP `fractal_sync`, `hw/fractal_sync_remote_rf.sv:163`. Patch: `fractal_sync.patch`

- **Cosa succede.** Un tile viene svegliato senza motivo, oppure non viene svegliato
- **Perché.** Le porte attive nello stesso ciclo vengono unite se hanno lo stesso identificativo, senza guardare il livello. Così una richiesta di una
  barriera si unisce alla risposta di un'altra
- **Correzione.** Si uniscono solo le richieste, e solo con stesso livello e stesso identificativo
- **Nell'immagine.** La porta 1 ha una richiesta con firma 2, la porta 2 una risposta con firma 1. Nell'originale `ignore_o[2]` sale: la risposta non
  viene tolta dalla coda, torna più tardi e sveglia di nuovo il tile 6

| Prima, 305 ns | Dopo, 305 ns |
|---|---|
| ![I5 prima](img/I5_prima.png) | ![I5 dopo](img/I5_dopo.png) |

### I6. Una barriera usa le direzioni di quella precedente
**Critico insieme all'altro (I6 e I7), PROVATO. Tile di base: sì.** File: `hw/fractal_sync_mp_rf.sv:264`. Patch: `fractal_sync.patch`

- **Cosa succede.** La risposta va anche dalla parte sbagliata dell'albero, e una barriera successiva si blocca
- **Perché.** Per ogni barriera si ricorda da che parte sono arrivate le richieste. A fine barriera la voce si libera, ma le direzioni non si
  cancellano mai
- **Quando.** Due barriere, una dopo l'altra, con stesso livello e identificativo ma tile diversi
- **Correzione.** La risposta cancella anche le direzioni. Nessun costo
- **Nell'immagine.** La voce 7 si libera (`reg_q` = 0), ma `sd_reg_q` resta 3, cioè "entrambe le parti"

| Prima, 1,485 µs | Dopo, 1,485 µs |
|---|---|
| ![I6 prima](img/I6_prima.png) | ![I6 dopo](img/I6_dopo.png) |

### I7. La tabella di un quadrante ha metà delle righe che servono
**Critico insieme all'altro (I6 e I7), PROVATO. Tile di base: sì.** File: `hw/trees/fractal_sync_{4x4,8x8,16x16,32x32}.sv`. Patch: `fractal_sync.patch`

- **Cosa succede.** Una richiesta viene buttata senza alcun errore, e la barriera non finisce
- **Perché.** Ogni rete di un quadrante ha 2 righe, ma i suoi 4 tile possono avere 4 barriere aperte
- **Quando.** 3 o 4 barriere con identificativi diversi attraversano insieme lo stesso quadrante
- **Correzione.** 4 righe per rete. Costo: 2 righe in più per rete in ogni nodo di livello 2
- **Nell'immagine.** `line_full` = 11, arriva la richiesta del tile 8 (`store` = 0001) e `write_line` resta 00. Il tile 8 resta bloccato

| Prima, 1,335 µs | Dopo, 1,335 µs |
|---|---|
| ![I7 prima](img/I7_prima.png) | ![I7 dopo](img/I7_dopo.png) |

### I8. Il FractalSync segnala un errore che non c'è
**Minore, PROVATO. Tile di base: sì.** File: IP `fractal_sync`, `hw/fractal_sync_neighbor.sv:93`. Patch: `fractal_sync.patch`

- **Cosa succede.** Il bit di errore vale 1 a riposo. Inoltre due vicini che arrivano in momenti diversi con lo stesso identificativo (1, 2 o 3)
  danno errore
- **Perché.** L'errore non dipende dal risveglio, e l'identificativo del primo arrivato viene ricordato per un ciclo solo
- **Correzione.** Errore solo insieme al risveglio, identificativo ricordato fino ad allora. Le barriere finivano bene anche prima
- **Prova.** `infra/tb_fsync_nbr`
- **Resta aperto.** Il bit 1 del registro STATUS (`hw/tile/obi_slave_fsync.sv:99`) dura un ciclo, quindi il software non riesce a leggerlo. Oggi
  nessuno lo usa

| Prima, 40 ns | Dopo, 45 ns |
|---|---|
| ![I8 prima](img/I8_prima.png) | ![I8 dopo](img/I8_dopo.png) |

### I9. Una cancellazione di evento va persa
**Minore, PROVATO. Tile di base: sì, in pratica solo con il cluster.** File: IP `event_unit_flex`, `rtl/event_unit_core.sv:288`. Patch: `event_unit_flex.patch`

- **Cosa succede.** Un evento cancellato da un altro core resta acceso
- **Perché.** Se nello stesso ciclo il core si sveglia con una lettura che cancella, vale solo una delle due cancellazioni
- **Correzione.** Valgono entrambe. Con la patch il banco di prova dell'IP dà 43 test passati e 0 falliti
- **Prova.** `infra/tb_eu_clear`

| Prima, 405 ns | Dopo, 405 ns |
|---|---|
| ![I9 prima](img/I9_prima.png) | ![I9 dopo](img/I9_dopo.png) |

## 7. Bug nei core: Spatz, core di controllo, RedMulE

Lo Spatz è il pezzo con più bug, e riguardano codice vettoriale normale. File nel modulo `spatz`, patch `spatz.patch`. Sono tutti anche nel tile di base.

**Prova comune.** `compute/tb_spatz` usa il vero `spatz_cc` con i parametri di MAGIA e confronta registri e memoria con il simulatore Spike. Un caso
per ogni bug: sull'originale falliscono, con la patch passano. In più, 540 programmi casuali senza errori. Un solo comando per tutti:

```bash
cd $BUGHUNT/out/compute
./tb_spatz/job.sh 8 24G 0:20:00 'tb_spatz/run.sh OLD; tb_spatz/run.sh NEW'
```

**Effetto sui test ONNX dell'SDK**, che fallivano già sull'hardware originale:

| Test | Errori prima | Errori dopo | Causa |
|---|---|---|---|
| gemm | 4096 su 4096 | 19 | SP14. I 19 rimasti vengono dal test: un modello numpy FP16 ne dà altrettanti |
| instancenorm | 2045 su 2048 | 0 | probabilmente SP1, non isolato |
| layernorm | 2031 su 2048 | 0 | come sopra |
| hardsigmoid, hardswish | 23 e 2 | 23 e 2 | il test: numpy FP16 dà gli stessi numeri |
| groupnorm | 1 | 1 | probabilmente il test, non dimostrato |
| batchnorm | - | - | usa `vfsqrt`, che questa configurazione non ha: eccezione corretta |

I test confrontano con un riferimento FP32 e accettano 100 ULP. Vicino a zero è quasi nulla: serve anche una tolleranza assoluta.

**Costo delle correzioni.** Tempo: al massimo 0,4% in più nei test ONNX misurati. L'area cresce (tabella delle dipendenze più grande), ma non è stata sintetizzata.

### SP1. Dipendenze tra registri vettoriali non viste
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_controller.sv:602`

- **Cosa succede.** Un'istruzione legge un registro prima che sia stato scritto, o lo scrive mentre un'altra lo sta ancora leggendo. Il risultato è sbagliato, senza errori
- **Perché.** La tabella delle dipendenze ricorda un solo lettore e un solo scrittore per registro, e solo per il primo registro di un gruppo. Con LMUL 8 il registro v28 non risulta parte del gruppo v24
- **Quando.** Codice vettoriale normale: `vle v0; vfsub ..,v0; vfadd ..,v0; vle v0`, oppure gruppi di registri che si sovrappongono
- **Correzione.** Ogni istruzione in corso conserva i suoi gruppi di sorgente e destinazione, e una nuova aspetta ogni sovrapposizione
- **Prova.** Casi `war, lmul_raw`

| Prima, 6,505 µs | Dopo, 6,505 µs |
|---|---|
| ![SP1 prima](img/SP1_prima.png) | ![SP1 dopo](img/SP1_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `scoreboard_q[1].prevent_chaining` | `0` | `1` |
| `vrf_rvalid_i` | `3` | `0` |

Secondo caso: l'istruzione 3 deve aspettare la 2, ma la sua maschera di dipendenze (`deps`) è 0.

| Prima, 6,575 µs | Dopo, 6,575 µs |
|---|---|
| ![SP1 secondo caso, prima](img/SP1b_prima.png) | ![SP1 secondo caso, dopo](img/SP1b_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `spatz_req_valid_o` | `1` | `0` |
| `scoreboard_q[3].deps` | `0` | `4` |
| `vrf_rvalid_i` | `3` | `0` |

### SP2. Risultati scritti con i dati di un'altra istruzione
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:480`

- **Cosa succede.** Un risultato viene scritto con la larghezza, la maschera o il tipo dell'istruzione successiva, oppure l'unità si blocca
- **Perché.** In uscita si usano i campi dell'istruzione che sta all'ingresso. Inoltre un'operazione veloce può uscire prima di una lenta partita prima
- **Quando.** Due operazioni diverse di seguito, per esempio una somma e un confronto
- **Correzione.** I campi viaggiano con l'istruzione, e chi ha latenza più corta aspetta
- **Prova.** Casi `fpu_to_ipu, fpu_order, cmp_next`

| Prima, 6,795 µs | Dopo, 6,795 µs |
|---|---|
| ![SP2 prima](img/SP2_prima.png) | ![SP2 dopo](img/SP2_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `stall` | `0` | `1` |
| `result_tag.id` | `2` | `0` |
| `result_valid` | `0xFFFF` | `0x0` |
| `vrf_we_o` | `1` | `0` |
| `vrf_waddr_o` | `0x38` | `0x0` |

Secondo caso: un confronto viene scritto come se fosse una somma.

| Prima, 6,495 µs | Dopo, 6,495 µs |
|---|---|
| ![SP2 secondo caso, prima](img/SP2b_prima.png) | ![SP2 secondo caso, dopo](img/SP2b_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `stall` | `0` | `1` |
| `vrf_we_o` | `1` | `0` |
| `vrf_wbe_o` | `0xFFFF` | `0x3` |
| `vrf_wdata_o` | `0x10001000000010000000100010001` | `0xD7` |

### SP3. Riduzioni che perdono operandi
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:699`

- **Cosa succede.** La somma di un vettore viene sbagliata
- **Perché.** L'operando sparisce se la load da cui dipende è in ritardo, e la riduzione può partire mentre l'unità intera è ancora occupata
- **Quando.** Una riduzione subito dopo una load, con la memoria lenta
- **Correzione.** L'operando resta finché non è usato, e la partenza aspetta entrambe le unità
- **Prova.** Casi `red_load, red_ipu`

| Prima, 6,745 µs | Dopo, 6,745 µs |
|---|---|
| ![SP3 prima](img/SP3_prima.png) | ![SP3 dopo](img/SP3_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `reduction_q[1]` | `0x0` | `0xC00042004400000000004400C0003C00` |

### SP4. Un risultato intero sovrascritto
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:1452`

- **Cosa succede.** Una scrittura nel banco registri cambia valore mentre aspetta
- **Perché.** L'unità intera non sa che il banco registri non ha ancora accettato
- **Quando.** `vmv.s.x` con il banco registri occupato
- **Correzione.** L'unità intera viene fermata finché la scrittura non è accettata
- **Prova.** Casi `vmv_s_x`

| Prima, 6,585 µs | Dopo, 6,585 µs |
|---|---|
| ![SP4 prima](img/SP4_prima.png) | ![SP4 dopo](img/SP4_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `vrf_wbe_o` | `0x1` | `0xF` |
| `is_ipu_busy` | `0` | `1` |

### SP5. Ultimi elementi di un'operazione che allarga
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:480`

- **Cosa succede.** Gli ultimi elementi sono calcolati partendo da 0
- **Perché.** Nella seconda metà la maschera di fine vettore viene applicata alla prima metà della sorgente
- **Quando.** Operazioni come `vfwadd` con una lunghezza che non riempie i registri
- **Correzione.** La maschera è spostata sulla metà giusta
- **Prova.** Casi `widen_tail`

| Prima, 6,525 µs | Dopo, 6,525 µs |
|---|---|
| ![SP5 prima](img/SP5_prima.png) | ![SP5 dopo](img/SP5_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `vrf_rdata_masked[1]` | `0x37E047A64467B33BB218B62D` | `0xC6BFC35E37E047A60000000000000000` |
| `operand1` | `0x37E047A64467B33BB218B62D` | `0xC6BFC35E37E047A60000000000000000` |
| `operand2` | `0xB331C0B944B5B337B9D5C325` | `0xC448B821B331C0B90000000000000000` |

### SP6. Zero, infinito e NaN da FP16 a FP32
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_pkg.sv.tpl:547`

- **Cosa succede.** 0,0 diventa 2^-15; infinito e NaN diventano numeri normali
- **Perché.** La conversione tratta ogni valore come un numero normale
- **Quando.** Qualsiasi operazione FP16 che allarga a FP32, se nei dati c'è uno zero
- **Correzione.** I casi speciali sono gestiti, denormalizzati compresi
- **Prova.** Casi `widen_special`

| Prima, 6,655 µs | Dopo, 6,655 µs |
|---|---|
| ![SP6 prima](img/SP6_prima.png) | ![SP6 dopo](img/SP6_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `operand1` | `0x3C00C000BC00000044003C00BC004000` | `0x3C00C000BC0000000000000000000000` |
| `operand2` | `0xBC00C000400044004200BC004200C000` | `0xBC00C000400044000000000000000000` |
| `vrf_wdata_o` | `0xC08000003F80000040800040` | `0xC08000003F80000040800000` |

### SP7. La fine di una store si perde
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vlsu.sv:605`

- **Cosa succede.** Lo Spatz si blocca
- **Perché.** La fine di una store e l'ultima scrittura di una load precedente usano la stessa porta nello stesso ciclo
- **Quando.** Load e store di seguito
- **Correzione.** La store aspetta un ciclo
- **Prova.** Casi `store_rsp`

| Prima, 6,675 µs | Dopo, 6,675 µs |
|---|---|
| ![SP7 prima](img/SP7_prima.png) | ![SP7 dopo](img/SP7_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `spatz_mem_finished_o` | `1` | `0` |

### SP8. Load e store con maschera
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vlsu.sv:722`

- **Cosa succede.** La load si blocca, o la store scrive elementi sbagliati
- **Perché.** La maschera v0 viene chiesta a nome di un'altra istruzione, o resta quella di prima. Per le store un solo contatore serve porte che avanzano separate
- **Quando.** Load e store con `v0.t`
- **Correzione.** Identificativo giusto, maschera cancellata a fine istruzione, una base per porta
- **Prova.** Casi `masked_load, masked_store`

| Prima, 6,565 µs | Dopo, 6,565 µs |
|---|---|
| ![SP8 prima](img/SP8_prima.png) | ![SP8 dopo](img/SP8_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `vrf_id_o[1]` | `2` | `1` |
| `vrf_rvalid_i` | `1` | `3` |

### SP9. Una store manda dati della store precedente
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vlsu.sv:1136`

- **Cosa succede.** In memoria arrivano dati vecchi
- **Perché.** Una porta senza elementi nell'ultima parola la mette in coda lo stesso, e la store dopo la usa
- **Quando.** Due store di seguito, la prima con lunghezza non multipla di 4
- **Correzione.** In coda entrano solo le porte con dati
- **Prova.** Casi `store_store`

| Prima, 6,585 µs | Dopo, 6,585 µs |
|---|---|
| ![SP9 prima](img/SP9_prima.png) | ![SP9 dopo](img/SP9_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `rob_push` | `15` | `1` |

### SP10. Accessi con indice: indice sbagliato
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vlsu.sv:458`

- **Cosa succede.** Si legge o si scrive all'indirizzo sbagliato
- **Perché.** Il passaggio alla parola di indici successiva guarda il totale dei byte, quindi una porta lenta prende l'indice dalla parola sbagliata
- **Quando.** `vluxei`/`vsuxei` con contese in memoria
- **Correzione.** Decide la parola che serve a ogni porta
- **Prova.** Casi `index_word`

| Prima, 6,945 µs | Dopo, 6,945 µs |
|---|---|
| ![SP10 prima](img/SP10_prima.png) | ![SP10 dopo](img/SP10_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `mem_counter_en` | `15` | `14` |
| `spatz_mem_req_valid` | `15` | `14` |

### SP11. Uno slide annuncia la fine troppo presto
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vsldu.sv:383`

- **Cosa succede.** L'istruzione dopo usa il registro prima dell'ultima scrittura
- **Perché.** La fine viene segnalata mentre l'ultima scrittura è ancora in attesa
- **Quando.** `vslide` seguito da un'istruzione sullo stesso registro
- **Correzione.** Identificativo e segnale di fine viaggiano con la scrittura
- **Prova.** Casi `slide_waw`

| Prima, 6,605 µs | Dopo, 6,605 µs |
|---|---|
| ![SP11 prima](img/SP11_prima.png) | ![SP11 dopo](img/SP11_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `vsldu_rsp_valid_o` | `1` | `0` |

### SP12. Istruzioni vuote che scrivono
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_controller.sv:980`

- **Cosa succede.** Con lunghezza 0 vengono scritti elementi
- **Perché.** Le unità non controllano se c'è qualcosa da fare
- **Quando.** `vl = 0`, oppure `vslideup` di una distanza pari o maggiore di `vl`
- **Correzione.** Queste istruzioni non partono
- **Prova.** Casi `vl0, slideup`

| Prima, 6,465 µs | Dopo, 6,465 µs |
|---|---|
| ![SP12 prima](img/SP12_prima.png) | ![SP12 dopo](img/SP12_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `spatz_req_valid_o` | `1` | `0` |

### SP13. Restringimento a 8 bit con maschera
**Maggiore, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:1226`

- **Cosa succede.** Vengono scritti anche gli elementi esclusi dalla maschera
- **Perché.** Manca il caso a 8 bit
- **Quando.** Operazioni `vn...` con risultato a 8 bit e `v0.t`
- **Correzione.** Aggiunto il caso
- **Prova.** Casi `narrow_mask`

| Prima, 6,525 µs | Dopo, 6,525 µs |
|---|---|
| ![SP13 prima](img/SP13_prima.png) | ![SP13 dopo](img/SP13_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `vreg_wbe_pre` | `0x0` | `0x4363` |
| `vrf_wbe_o` | `0x1F` | `0x3` |

### SP14. Virgola mobile scalare a 16 bit
**Critico, PROVATO.** File: `hw/ip/spatz/src/spatz_vfu.sv:341, spatz_decoder.sv:1571`

- **Cosa succede.** `feq.h` restituisce 0x10000 invece di 0, quindi un `if (alpha != 0)` prende il ramo sbagliato: il test ONNX `gemm` dava tutti zeri
- **Perché.** Le operazioni scalari lavorano su tutta la parola come se fossero vettoriali. Inoltre l'arrotondamento scritto nell'istruzione era ignorato, e mancavano estensione del segno e NaN-boxing
- **Quando.** Codice scalare FP16 sullo Spatz
- **Correzione.** Una sola corsia per le operazioni scalari, arrotondamento dell'istruzione, valori estesi come chiede lo standard
- **Prova.** Casi `scalar`

| Prima, 785 ns | Dopo, 785 ns |
|---|---|
| ![SP14 prima](img/SP14_prima.png) | ![SP14 dopo](img/SP14_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `fpu_vectorial_op` | `1` | `0` |
| `result` | `0x6042` | `0x40` |
| `vfu_rsp_o.result` | `0x6042` | `0x40` |

### SP15. Istruzioni non supportate accettate in silenzio
**Maggiore, PROVATO.** File: `hw/ip/snitch/src/snitch.sv`

- **Cosa succede.** Confronti interi (`vmseq`...`vmsgt`) e operazioni con riporto danno 0, i segmenti (`vlseg`) girano come load normali
- **Perché.** L'hardware non le ha, ma il decoder le lascia passare
- **Quando.** Solo se il compilatore le genera. L'SDK non le usa
- **Correzione.** Ora danno un'eccezione di istruzione illegale
- **Prova.** Casi `unsupported`

| Prima, 6,465 µs | Dopo, 6,465 µs |
|---|---|
| ![SP15 prima](img/SP15_prima.png) | ![SP15 dopo](img/SP15_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `illegal_inst` | `0` | `1` |
| `acc_qvalid_o` | `1` | `0` |

### CV1. Il debugger legge la causa sbagliata dell'arresto
**Minore, PROVATO. Tile di base: sì.** File: IP `cv32e40px`, `rtl/cv32e40px_controller.sv:1020`. Patch: `cv32e40px.patch`

- **Cosa succede.** Un core fermato mentre aspetta un evento (`cv.elw`) dice "breakpoint" invece di "fermato dal debugger"
- **Perché.** Il segnale che ricorda la richiesta di arresto non viene impostato in quello stato
- **Correzione.** Viene impostato. Nessun effetto sul software
- **Prova.** `compute/tb_elw_debug`, "halt while waiting"

| Prima, 1,219 µs | Dopo, 1,219 µs |
|---|---|
| ![CV1 prima](img/CV1_prima.png) | ![CV1 dopo](img/CV1_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `cause` | `1` | `3` |

### CV2. Un passo del debugger sopra un'attesa perde l'evento
**Maggiore, solo in debug, PROVATO. Tile di base: sì.** File: `rtl/cv32e40px_controller.sv:712`. Patch: `cv32e40px.patch`

- **Cosa succede.** Dopo un `stepi` su `cv.elw` il core è ancora sulla stessa istruzione, ma l'evento è già stato consumato. Il passo dopo aspetta per sempre
- **Perché.** Il passo singolo sostituisce lo stato di attesa con quello di ingresso in debug
- **Correzione.** Il passo finisce quando finisce l'attesa. **Cambia ciò che vede il debugger:** un passo può durare finché arriva l'evento
- **Prova.** `compute/tb_elw_debug`, "step over a pending event" e "step onto a wait"

| Prima, 563 ns | Dopo, 563 ns |
|---|---|
| ![CV2 prima](img/CV2_prima.png) | ![CV2 dopo](img/CV2_dopo.png) |

Segnali diversi in quell'istante:

| Segnale | Prima | Dopo |
|---|---|---|
| `ctrl_fsm_cs` | `0xD` | `0x7` |

### RM1. RedMulE: indice fuori dal vettore
**Minore, RAGIONATO, solo RTL. Tile di base: sì.** File: IP `redmule`, `rtl/redmule_scheduler.sv:775`. Patch: `redmule.patch`

- **Cosa succede.** L'hardware oggi è giusto: l'indice 8 non viene mai raggiunto. SpyGlass però si ferma lì e tratta tutto lo scheduler come una scatola
  chiusa, quindi quel file non è mai stato controllato
- **Correzione.** Il ciclo ha un limite costante. Stessa logica. Nessuna immagine, perché non c'è un valore sbagliato

## 7b. Bug nella parte scalare dei core

Lo Spatz contiene un piccolo core scalare, Snitch, che esegue il codice normale e passa le istruzioni vettoriali all'unità vettoriale.

**Prova comune.** `cores/tb_snitch` confronta il vero `spatz_cc_wrapper` con Spike; `cores/tb_cv32` confronta `cv32e40px_top` con un modello scritto dai
documenti del core. Con le patch: 1000 programmi casuali per ognuna di 19 classi più 8000 misti su Snitch, 1500 per ognuna di 16 configurazioni su cv32e40px,
nessun errore. Dopo la correzione i tempi sono un po' più avanti, perché il core aspetta dove prima non aspettava.

```bash
cd $BUGHUNT/out/cores
./job.sh 14 24G 1:00:00 'tb_snitch/run.sh OLD; tb_snitch/run.sh NEW'
./job.sh 14 24G 0:30:00 'tb_cv32/run.sh OLD; tb_cv32/run.sh NEW'
```

### SN1. Una lettura vettoriale supera la scrittura scalare prima di lei
**Critico, PROVATO. Tile di base: sì.** File: `snitch.sv:3496`, `spatz_fpu_sequencer.sv:594`. Patch: `spatz.patch`

- **Cosa succede.** `sw` e poi `vle32.v` della stessa parola: la `vle` legge il valore vecchio. Lo stesso con `fsw` e poi `vle`, `flw` e poi `vse`, un'atomica e poi `vle`
- **Perché.** Accessi interi, in virgola mobile e vettoriali arrivano alla L1 da porte diverse, e nessuno controllava l'ordine tra tutte e tre
- **Quando.** Un task scrive un dato con il core scalare e subito dopo lo carica in un vettore, mentre la L1 è contesa. `flw`/`vse` e le atomiche sbagliano anche senza contesa
- **Correzione.** Un accesso aspetta quelli precedenti delle altre porte, solo quando possono toccare lo stesso dato
- **Effetto collaterale.** Qualche ciclo di attesa: nel test ONNX `gemm` 4 cicli su 42131
- **Prova.** `cores/tb_snitch`, casi `sn1_*`. Porta 4 = scalare, porte 0-3 = vettoriali, `wen` = 0 è una scrittura

| Prima, 935 ns | Dopo, 1,155 µs |
|---|---|
| ![SN1 prima](img/SN1_prima.png) | ![SN1 dopo](img/SN1_dopo.png) |

### SN2. Un'istruzione CSR in attesa scrive a ogni ciclo
**Maggiore, PROVATO. Tile di base: sì.** File: `snitch.sv:2919`. Patch: `spatz.patch`

- **Cosa succede.** `csrrw a4, fflags, a4` dopo un'operazione in virgola mobile scambia i due valori a ogni ciclo di attesa. Alla fine sono sbagliati entrambi
- **Perché.** La scrittura del registro non guardava se l'istruzione era ferma
- **Quando.** Lettura e scrittura di `fflags`, `frm` o `fcsr` mentre un'operazione è in corso
- **Correzione.** Si scrive solo quando l'istruzione va avanti. Nessun costo
- **Prova.** Caso `sn2_csrrw_wait`

| Prima, 905 ns | Dopo, 1,005 µs |
|---|---|
| ![SN2 prima](img/SN2_prima.png) | ![SN2 dopo](img/SN2_dopo.png) |

### SN3. Un'interruzione si perde e lo Spatz non esegue più nessun task
**Critico, PROVATO. Tile di base: sì.** File: `snitch.sv:2912`, `:3167`, `:3468`. Patch: `spatz.patch`

- **Cosa succede.** Il comando START arriva mentre il core è fermo su una scrittura. Le interruzioni vengono spente ma il salto al gestore non avviene: restano spente per sempre
- **Quando.** È la situazione del ciclo di attesa di `spatz_crt0.S`: un nuovo START subito dopo la fine del task precedente. Su 180 combinazioni di ritardi, 31 si bloccano. La prova usa una copia della struttura di quel file, non il file stesso
- **Secondo caso.** Se l'interruzione arriva insieme a un accesso in memoria, l'accesso parte e poi viene rifatto dopo il gestore: un `amoadd` somma due volte. Serve codice che riaccende le interruzioni dentro un task, che oggi non c'è
- **Correzione.** Lo stato delle interruzioni cambia solo quando il salto avviene davvero; un accesso interrotto non parte; uno già offerto alla memoria viene finito
- **Prova.** Casi `sn3_lost_irq` e `sn3_double_amo`, più programmi casuali con interruzioni

| Prima, 565 ns | Dopo, 655 ns |
|---|---|
| ![SN3 prima](img/SN3_prima.png) | ![SN3 dopo](img/SN3_dopo.png) |

| Prima, 4,295 µs | Dopo, 4,295 µs |
|---|---|
| ![SN3b prima](img/SN3b_prima.png) | ![SN3b dopo](img/SN3b_dopo.png) |

### SN4. `-1 / 1` dà 0
**Critico, PROVATO. Tile di base: sì.** File: `spatz_serdiv.sv:93`. Patch: `spatz.patch`

- **Cosa succede.** La divisione scalare con segno di -1 per 1 dà 0, e il resto dà -1
- **Perché.** Per contare gli zeri iniziali di un numero negativo si aggiunge un bit 0. Per -1 il risultato è tutto zero, cioè il caso "vuoto"
- **Correzione.** Il bit aggiunto è 1. Cambia solo questo caso
- **Prova.** Caso `sn4_div`

| Prima, 905 ns | Dopo, 1,015 µs |
|---|---|
| ![SN4 prima](img/SN4_prima.png) | ![SN4 dopo](img/SN4_dopo.png) |

### SN5. La risposta di `fmv.x.w` viene ritirata
**Minore, PROVATO. Tile di base: sì.** File: `spatz_fpu_sequencer.sv:760`. Patch: `spatz.patch`

- **Cosa succede.** Una risposta offerta sparisce e torna più tardi. Il valore finale è giusto, ma il protocollo è violato e la simulazione si ferma su un'asserzione
- **Correzione.** La scrittura nei registri in virgola mobile non blocca più la risposta verso Snitch
- **Prova.** Caso `sn5_fmv_x_w`. Il "prima" finisce lì perché l'asserzione ferma la simulazione

| Prima, 1,075 µs | Dopo, 1,175 µs |
|---|---|
| ![SN5 prima](img/SN5_prima.png) | ![SN5 dopo](img/SN5_dopo.png) |

### SN6. `fence` non aspetta gli accessi vettoriali
**Maggiore, PROVATO. Tile di base: sì.** File: `snitch.sv:536`. Patch: `spatz.patch`

- **Cosa succede.** `vle32.v; fence; lw`: la `lw` parte mentre la `vle` sta ancora leggendo
- **Quando.** Protocolli tra tile che usano `fence` dopo letture vettoriali
- **Correzione.** `fence` aspetta anche gli accessi vettoriali e in virgola mobile
- **Prova.** Caso `sn6_fence`

| Prima, 925 ns | Dopo, 1,205 µs |
|---|---|
| ![SN6 prima](img/SN6_prima.png) | ![SN6 dopo](img/SN6_dopo.png) |

### SN7. Un'atomica risponde prima di aver scritto
**Maggiore, PROVATO. Tile di base: sì.** File: IP `obi`, `src/obi_atop_resolver.sv:188`. Patch: `obi.patch`

- **Cosa succede.** Il valore vecchio torna al core due cicli prima che il nuovo sia in memoria. Una `vle` da un'altra porta legge ancora il vecchio
- **Correzione.** La risposta aspetta la scrittura. Serve insieme a SN1
- **Effetto collaterale.** 4 cicli in più per ogni atomica dello Spatz sulla sua L1. Il blocco è lo stesso usato dalle atomiche del core di controllo e degli altri tile, che rallentano anche loro: decisione D11
- **Prova.** Caso `sn1_amo_vle`. Le prove di M2, M3 e M4 passano anche con questa correzione

| Prima, 915 ns | Dopo, 1,055 µs |
|---|---|
| ![SN7 prima](img/SN7_prima.png) | ![SN7 dopo](img/SN7_dopo.png) |

### SN8. `fflags` letto subito dopo un'operazione non ha i suoi flag
**Minore, PROVATO. Tile di base: sì.** File: `spatz_controller.sv:890`, `snitch.sv:3135`. Patch: `spatz.patch`

- **Perché.** L'attesa finisce un ciclo prima che i flag arrivino, e non vede un'istruzione ancora in coda
- **Correzione.** Si conta anche la coda, e si leggono i flag che arrivano in quel ciclo
- **Prova.** Caso `sn8_fflags`

| Prima, 925 ns | Dopo, 1,025 µs |
|---|---|
| ![SN8 prima](img/SN8_prima.png) | ![SN8 dopo](img/SN8_dopo.png) |

I quattro che seguono sono nel core `cv32e40px`, usato sia come core di controllo sia nel cluster.

### CR1. Flag FP16 in ritardo
**Minore, PROVATO. Tile di base: sì.** File: `rtl/cv32e40px_decoder.sv:893`, `:1350`, `:1480`. Patch: `cv32e40px.patch`

- **Cosa succede.** Una lettura di `fflags` dopo una somma o un prodotto FP16 non vede i flag; una scrittura viene poi sovrascritta
- **Perché.** Il decoder dichiara 1 ciclo, l'unità ne usa 2
- **Quando.** Solo con assembly scritto a mano: il compilatore di MAGIA non genera aritmetica FP16 per questi core
- **Prova.** `cores/tb_cv32`, casi `cr1_*`

| Prima, 181 ns | Dopo, 185 ns |
|---|---|
| ![CR1 prima](img/CR1_prima.png) | ![CR1 dopo](img/CR1_dopo.png) |

### CR2. Un'attesa di evento alla fine di un ciclo hardware lo rende infinito
**Maggiore, PROVATO. Tile di base: sì.** File: `rtl/cv32e40px_controller.sv:1027`, `rtl/cv32e40px_id_stage.sv:1627`. Patch: `cv32e40px.patch`

- **Cosa succede.** Se l'ultima istruzione di un ciclo hardware è `cv.elw`, il contatore non scende e il ciclo non finisce mai
- **Quando.** Un ciclo che finisce con un'attesa, per esempio una barriera. Il manuale del core non lo vieta. Non è stato cercato se l'SDK contiene un ciclo così
- **Correzione.** La decisione si prende quando l'attesa è finita
- **Prova.** Casi `cr2_*`, ciclo interno ed esterno

| Prima, 181 ns | Dopo, 181 ns |
|---|---|
| ![CR2 prima](img/CR2_prima.png) | ![CR2 dopo](img/CR2_dopo.png) |

### CR3. Ciclo hardware con contatore a zero
**Minore, PROVATO. Tile di base: sì.** File: `rtl/cv32e40px_controller.sv:610`, `:830`. Patch: `cv32e40px.patch`

- **Cosa succede.** Se il contatore è 0 e l'ultima istruzione scrive un CSR, il contatore passa a 0xFFFFFFFF: circa 4 miliardi di giri
- **Correzione.** Lo stesso controllo che hanno già le altre istruzioni
- **Prova.** Caso `cr3_csr_ends_empty_loop`

| Prima, 177 ns | Dopo, 183 ns |
|---|---|
| ![CR3 prima](img/CR3_prima.png) | ![CR3 dopo](img/CR3_dopo.png) |

### CR4. Il passo singolo esce da un ciclo hardware
**Minore, PROVATO. Tile di base: sì.** File: `rtl/cv32e40px_controller.sv:718`, `:920`, `:1143`. Patch: `cv32e40px.patch`

- **Cosa succede.** Un passo del debugger su una scrittura CSR a fine ciclo porta fuori dal ciclo, anche se restano giri da fare
- **Correzione.** Il passo aspetta il nuovo indirizzo
- **Prova.** Caso `cr4_step_csr_ends_loop`

| Prima, 3,747 µs | Dopo, 3,749 µs |
|---|---|
| ![CR4 prima](img/CR4_prima.png) | ![CR4 dopo](img/CR4_dopo.png) |

## 7c. Bug in RedMulE e nel suo controllore

**Prova comune.** `redmule/tb_redmule` usa il vero RedMulE di MAGIA su una memoria che rifiuta richieste a caso, come fa la L1 contesa, e confronta ogni bit
con un modello. Con le patch: 25 serie da 400 lavori casuali, nessun errore. Senza patch: 51 lavori sbagliati su 400 con sole dimensioni casuali e nessuna
attesa, 165 con le operazioni min/max, 313 con FP8. I test di oggi non li vedono perché usano dimensioni multiple di 8 o 16 e poca contesa.

```bash
cd $BUGHUNT/out/redmule
./job.sh 4 16G 0:15:00 'cd tb_redmule; ./build.sh OLD; ./build.sh NEW; ./run.sh OLD; ./run.sh NEW'
```

M, N, K: X ha M righe e N colonne, W ha N righe e K colonne, Y e Z hanno M righe e K colonne. **Costo delle correzioni:** la fine del lavoro arriva
2 cicli dopo, il calcolo dura uguale. Area e timing non sintetizzati.

### RM2. Righe inesistenti di W entrano nel calcolo
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:385`. Patch: `redmule.patch`

- **Cosa succede.** Con N = 9 l'array lavora su 16 righe di W. Le 7 in più vengono lette dalla memoria dopo W, e solo le ultime 2 sono azzerate
- **Quando.** N maggiore di 8 e non multiplo di 8, e dopo W ci sono dati che letti in FP16 sono infiniti o NaN: interi, FP32, FP8. Tutta la colonna del risultato diventa NaN
- **Correzione.** Si azzera tutto il blocco di riempimento
- **Prova.** Caso RM2: M=3 N=9 K=6

| Prima, 575 ns | Dopo, 575 ns |
|---|---|
| ![RM2 prima](img/RM2_prima.png) | ![RM2 dopo](img/RM2_dopo.png) |

### RM3. Min e max contano anche gli zeri di riempimento
**Critico, PROVATO. Tile di base: sì.** File: `rtl/x_buffer/redmule_x_buffer.sv:128`, `rtl/w_buffer/redmule_w_buffer.sv:57`. Patch: `redmule.patch`

- **Cosa succede.** Un massimo che dovrebbe essere negativo esce 0, e così un minimo positivo
- **Perché.** Le righe mancanti valgono 0. Per una somma 0 non cambia niente, per min e max sì
- **Quando.** Ogni operazione min/max con N fino a 8, o non multiplo di 8
- **Correzione.** Per queste operazioni il riempimento è NaN, che min e max ignorano per standard
- **Prova.** Caso RM3

| Prima, 545 ns | Dopo, 545 ns |
|---|---|
| ![RM3 prima](img/RM3_prima.png) | ![RM3 dopo](img/RM3_dopo.png) |

### RM4. FP8 sbagliato se una riga non è allineata a 4 byte
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_streamer.sv:324`, `:487`. Patch: `redmule.patch`

- **Perché.** La conversione da FP8 a FP16 raddoppia i byte prima che i dati vengano riallineati, quindi lo spostamento è la metà di quello giusto. Lo stesso in scrittura
- **Quando.** FP8 con K o N dispari, o matrici non allineate a 4 byte
- **Correzione.** La conversione viene dopo il riallineamento in lettura, e prima in scrittura
- **Effetto collaterale.** La logica della conversione cambia posto: da controllare in sintesi
- **Prova.** Caso RM4: 110 elementi sbagliati su 120

| Prima, 335 ns | Dopo, 335 ns |
|---|---|
| ![RM4 prima](img/RM4_prima.png) | ![RM4 dopo](img/RM4_dopo.png) |

### RM5. La fine del lavoro viene annunciata prima delle ultime scritture
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_ctrl.sv:204`. Patch: `redmule.patch`

- **Cosa succede.** L'evento arriva mentre le ultime 1 o 2 righe aspettano ancora la L1. Il software legge dati vecchi. Se c'è un secondo lavoro in coda, può sparire o scrivere tutti zeri
- **Quando.** L1 contesa a fine lavoro. I kernel FP16 dell'SDK mettono in coda due lavori
- **Correzione.** L'evento parte quando la coda di scrittura è vuota
- **Prova.** Caso RM5: due lavori e un'attesa di 40 cicli

| Prima, 845 ns | Dopo, 1,255 µs |
|---|---|
| ![RM5 prima](img/RM5_prima.png) | ![RM5 dopo](img/RM5_dopo.png) |

### RM6. Larghezza di Y letta troppo presto
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:542`. Patch: `redmule.patch`

- **Cosa succede.** Con K = 17 i blocchi sono larghi 16 e 1. Il primo blocco del gruppo di righe successivo prende la larghezza 1: le altre 15 colonne partono da valori rimasti nell'array
- **Quando.** M maggiore di 8, K non multiplo di 16 e un'attesa della L1 verso la fine di un blocco
- **Correzione.** Il contatore segue le partenze di Y e non le scritture di Z
- **Prova.** Caso RM6: 120 elementi sbagliati su 272

| Prima, 1,195 µs | Dopo, 1,195 µs |
|---|---|
| ![RM6 prima](img/RM6_prima.png) | ![RM6 dopo](img/RM6_dopo.png) |

### RM7. Un lavoro dipende da quello precedente
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:215`. Patch: `redmule.patch`

- **Cosa succede.** Lo stesso lavoro dà il risultato giusto da solo e sbagliato dopo un altro
- **Perché.** Un registro interno, `x_shift_offs_q`, non viene azzerato a fine lavoro
- **Quando.** Per esempio N = 24 o 40, poi un altro lavoro, con la L1 contesa
- **Correzione.** Il registro si azzera come gli altri
- **Prova.** Caso RM7: 7 risultati sbagliati su 16 nel secondo lavoro

| Prima, 1,815 µs | Dopo, 1,815 µs |
|---|---|
| ![RM7 prima](img/RM7_prima.png) | ![RM7 dopo](img/RM7_dopo.png) |

### RM8. X letto dal buffer vuoto
**Critico, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:813`. Patch: `redmule.patch`

- **Cosa succede.** Se X arriva tardi, le prime colonne di un blocco usano un elemento vecchio
- **Perché.** Il controllo suppone un buffer pieno di 16 elementi, ma un blocco può averne 8
- **Quando.** N maggiore di 16 con resto da 1 a 8 (24, 40, 72) e X in ritardo
- **Correzione.** Si contano gli elementi presenti, e il motore aspetta quando non ce ne sono. Costa cicli solo dove prima il risultato era sbagliato
- **Prova.** Caso RM8: 48 elementi sbagliati su 512

| Prima, 1,735 µs | Dopo, 1,725 µs |
|---|---|
| ![RM8 prima](img/RM8_prima.png) | ![RM8 dopo](img/RM8_dopo.png) |

### RM9. Un blocco di Z scritto due volte
**Critico ma raro, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:646`. Patch: `redmule.patch`

- **Cosa succede.** Tutti i blocchi successivi finiscono un posto più avanti, e il lavoro dopo si blocca
- **Perché.** Un'attesa proprio sull'ultimo elemento del blocco: l'altezza passa a quella del blocco dopo e il conteggio non si ferma
- **Quando.** K maggiore di 16 e non multiplo di 16, W in ritardo per tutta una scrittura: 1 lavoro su 1600 con attese lunghe
- **Correzione.** L'altezza viene ricordata dall'inizio del blocco
- **Prova.** Caso RM9, sull'RTL con tutte le altre correzioni meno questa. Sull'originale da solo non è stato isolato, perché quella prova sbaglia prima per altri bug

![L'altezza passa da 16 a 6 mentre il conteggio è ancora aperto, 1643,775 µs](img/RM9_prima.png)

### RM10. STATUS dice "libero" subito dopo il via
**Maggiore, PROVATO. Tile di base: sì.** File: `rtl/ctrl/redmule_target_decoder.sv:73`. Patch: `redmule.patch`

- **Cosa succede.** Una lettura di STATUS nel ciclo dopo il comando di partenza dà 0: un'attesa in polling finisce subito e legge Z non calcolato
- **Quando.** Lettura accettata proprio nel ciclo dopo la scrittura. Non è stato misurato se il core di MAGIA può arrivarci così presto
- **Correzione.** STATUS mostra anche la partenza in corso
- **Prova.** Caso RM10: tre letture danno 0 1 1 invece di 1 1 1

| Prima, 185 ns | Dopo, 185 ns |
|---|---|
| ![RM10 prima](img/RM10_prima.png) | ![RM10 dopo](img/RM10_dopo.png) |

### RM11. Lettura da una FIFO vuota
**Minore, PROVATO. Tile di base: sì.** File: `rtl/redmule_scheduler.sv:176`. Patch: `redmule.patch`

- **Cosa succede.** Scatta un'asserzione e la simulazione si ferma. L'hardware è giusto, perché la FIFO ignora la richiesta
- **Correzione.** Lo stesso controllo già presente per Y e Z
- **Prova.** Caso RM11

| Prima, 2,425 µs | Dopo, 2,425 µs |
|---|---|
| ![RM11 prima](img/RM11_prima.png) | ![RM11 dopo](img/RM11_dopo.png) |

### RM12. Due errori di lint sul formato numerico
**Minore, RAGIONATO, solo lint.** File: `rtl/redmule_streamer.sv:32`. Patch: `redmule.patch`

- Il parametro `FpFormat` era un intero e ora ha il tipo giusto. Il valore era già corretto

### HC1. Leggere un registro di comando lo esegue
**Maggiore, PROVATO. Tile di base: sì.** File: IP `hwpe-ctrl`, `rtl/hwpe_ctrl_target.sv:267`. Patch: `hwpe-ctrl.patch`

- **Cosa succede.** Una lettura di COMMIT_TRIGGER fa partire un lavoro, una di SOFT_CLEAR ferma quello in corso, che non manda più il suo evento
- **Quando.** Un debugger o un programma che stampa tutti i registri. L'SDK li scrive soltanto
- **Correzione.** Solo una scrittura è un comando
- **Prova.** Casi HC1a e HC1b

| Prima, 1,025 µs | Dopo, 1,045 µs |
|---|---|
| ![HC1 prima](img/HC1_prima.png) | ![HC1 dopo](img/HC1_dopo.png) |

### HC2. Dopo SOFT_CLEAR = 1 nessun lavoro parte più
**Maggiore, PROVATO. Tile di base: sì.** File: IP `hwpe-ctrl`, `rtl/hwpe_ctrl_target.sv:357`. Patch: `hwpe-ctrl.patch`

- **Cosa succede.** Il motore viene fermato, ma risulta in corso per sempre
- **Quando.** SOFT_CLEAR = 1 (solo il motore) durante un lavoro. L'SDK scrive 0, che azzera tutto e funziona
- **Correzione.** Anche questo comando chiude il lavoro. Quelli già in coda restano e possono partire
- **Prova.** Caso HC2

| Prima, 605 ns | Dopo, 605 ns |
|---|---|
| ![HC2 prima](img/HC2_prima.png) | ![HC2 dopo](img/HC2_dopo.png) |

## 8. Problemi provati che chiedono una tua scelta

Qui la correzione cambia il comportamento, le prestazioni o il modo di programmare. Non è nelle patch principali. Dove una soluzione è
stata provata, la patch sta in `patch/proposte/`.

### D1. Due strade per le atomiche sulla stessa L1 (M6)
**Maggiore, PROVATO. Tile di base: sì.**

- **Cosa succede.** Lo Spatz fa le atomiche sulla sua L1 con un risolutore; il core di controllo e gli altri tile ne usano un altro. I due
  non si vedono: se lavorano insieme sulla stessa parola, alcune somme si perdono
- **Prova.** `magia/tb_two_paths`: 125 somme perse su 400. Sul tile intero, con core di controllo e Spatz che fanno insieme 500
  `amoadd.w` a testa, il contatore arriva a 877 invece di 1000. Con la proposta arriva a 1000, nello stesso tempo totale (112 µs)
- **Rifare la prova sul tile:** applicare `patch/proposte/magia_test_atomiche.patch` e lanciare il test `spatz_tests/atomic_race_spatz_test`, con e senza
  `patch/proposte/spatz_atomiche_una_strada.patch` nel modulo `spatz`
- Lo stesso vale per una scrittura normale fatta direttamente in L1 tra la lettura e la scrittura di un'atomica, per esempio la `sw` che
  libera un lock mentre un altro tile lo interroga con `amoswap`

![Le due strade leggono lo stesso valore, 165 ns](img/M6.png)

| Scelta | Pro | Contro |
|---|---|---|
| **a. Mandare le atomiche dello Spatz sulla strada comune** (proposta) | una sola strada, modifica piccola | quelle atomiche diventano più lente; le `sw` che liberano un lock restano un problema |
| b. Bloccare il banco durante l'atomica | copre anche le scritture normali | modifica grande nell'interconnessione, timing da rifare |
| c. Solo una regola scritta | nessuna modifica | ogni parola va usata da una strada sola, i lock vanno liberati con `amoswap` |

**Consiglio:** a, più la regola di liberare i lock con `amoswap`.

### D2. Multicast larghi che si incrociano: blocco della rete
**Critico, PROVATO. Tile di base: sì.**

- **Cosa succede.** Due multicast di tile diversi con percorsi che si incrociano si bloccano per sempre
- **Perché.** Un multicast occupa più uscite di un router. Ognuno dei due ne ha già presa una e aspetta quella dell'altro
- **Prova.** `noc/tb_mcast_deadlock`: con due router e pacchetti di 9 pezzi si ferma dopo 142 multicast per tile. Con `+serial`, cioè uno alla
  volta, passa
- Anche i multicast stretti, di 2 pezzi, prendono le uscite allo stesso modo, ma non sono stati simulati

![Ognuno tiene l'uscita che serve all'altro, 31,355 µs](img/D3_blocco.png)

| Scelta | Pro | Contro |
|---|---|---|
| **a. Regola software: un multicast largo alla volta nella mesh** | provata, nessuna modifica hardware | serve una barriera tra un multicast e l'altro. Multicast di riga su righe diverse non si incrociano e possono andare insieme |
| b. Router che tiene il pacchetto intero e prende tutte le uscite insieme | risolve in hardware | molta più memoria per router. Le sole FIFO più profonde non bastano |
| c. Un gettone globale per il multicast | poca area | un segnale nuovo in tutta la mesh, latenza in più |

**Consiglio:** a subito, scritta nel README (`patch/proposte/magia_readme_collettive.patch`); b solo se servono multicast contemporanei.

### D3. Riduzione intera su tutta la mesh: somma sbagliata
**Maggiore, PROVATO. Tile di base: sì.**

- **Cosa succede.** Con la maschera "tutti", o con la destinazione in mezzo a una riga, un router riceve tre operandi o più. L'unità ne somma due e
  butta gli altri. In simulazione si ferma su un'asserzione, sul chip il risultato è sbagliato
- **Prova.** `noc/tb_red_order`, seconda esecuzione (`+mesh`). Il README oggi permette questa maschera

![Gli ingressi 0, 1 e 4 vengono accettati (`ready_o` = 0x13), ma si sommano solo 0 e 1, 95 ns](img/D4_somma.png)

| Scelta | Pro | Contro |
|---|---|---|
| **a. Regola software: prima le righe, poi le colonne, con la destinazione sul bordo** | funziona con NOC-2 corretto (400 somme su 400) | due passaggi |
| b. Unità che somma in più passi | la maschera "tutti" funziona | nuovo hardware e nuova verifica |

**Consiglio:** a, e correggere il README (stessa patch di D2). Le barriere (`LSBAND`) non hanno questo limite.

### D4. Le barriere ad anello usano lo stesso identificativo di quelle di riga (I10)
**Maggiore, PROVATO. Tile di base: sì.** File: `sw/utils/fsync_mm_api.h`

- **Cosa succede.** Un tile esce troppo presto da `fsync_mm_rows` o `fsync_mm_cols`
- **Quando.** `fsync_mm_hring` seguita da `fsync_mm_rows` senza una barriera globale in mezzo. Lo fa `fsync_extended_test_mm.c` con le colonne
- **Prova.** `infra/tb_fsync_tree`: `+mode=ring` fallisce anche con l'RTL corretto, `+mode=ring_own_id` passa

| Scelta | Pro | Contro |
|---|---|---|
| **a. Un identificativo proprio per i bordi dell'anello, `id + MESH_SIZE`** | trasparente, solo software | da applicare a tutte le copie dell'API |
| b. Scrivere che dopo un anello serve una barriera globale | nessuna modifica | facile da dimenticare |

**Consiglio:** a. Le patch sono `patch/proposte/magia_anelli_id_proprio.patch` e, per lo stesso difetto nell'SDK,
`patch/proposte/magia-sdk_anelli_id_proprio.patch`. L'idea è provata sul banco; quella dell'SDK non è stata eseguita, perché nessun suo test usa gli anelli.

### D5. `lr.w`/`sc.w` tra core diversi
**Maggiore, RAGIONATO.** Anche con M4 corretto, due core che fanno insieme `lr.w`/`sc.w` sulla stessa parola possono riuscire entrambi (A lr, B lr, B sc,
B lr, A sc), perché hanno lo stesso identificativo.

- **a.** Portare l'identificativo del tile fino al risolutore: soluzione completa, ma serve anche un tempo massimo per le prenotazioni abbandonate
- **b.** Scrivere che tra core diversi si usano solo le AMO. **Consiglio:** b, è il caso di tutto il software di oggi tranne il lock MCS

### D6. `fence.i` non svuota la cache istruzioni di core di controllo e cluster
**RAGIONATO.** Conta solo se si carica codice nuovo dopo l'avvio. Non basta un filo: serve un impulso dal core, uno stallo fino alla fine dello
svuotamento, e una cache che scarti le letture in volo. `infra/tb_icache` con `+flush=2` mostra che uno svuotamento con una lettura aperta
riporta dentro la riga vecchia. Lo Spatz è già collegato e corretto.

### D7. Errori che nessuno vede
**RAGIONATI.**

- **Letture di istruzioni.** La cache non segnala mai un errore: la riga sbagliata viene conservata ed eseguita. Nessun core di MAGIA usa un ingresso di
  errore, quindi correggere solo la cache non basta
- **iDMA.** I motori sono generati senza gestione degli errori: una lettura da un tile spento risulta finita bene
- **Consiglio:** decidere insieme un evento di errore, da mandare all'Event Unit

### D8. Spatz: tre comportamenti fuori standard, provati e non corretti

| Problema | Gravità | Se lo si corregge |
|---|---|---|
| `vslidedown` oltre la fine del gruppo restituisce il registro successivo invece di 0 | maggiore | serve una maschera in lettura in `spatz_vsldu.sv` |
| I confronti FP con maschera scrivono 0 negli elementi esclusi; lo standard chiede il valore vecchio o 1 | maggiore | serve leggere anche la destinazione |
| `vfredosum` non rispetta l'ordine delle somme, differenza di 1 ULP | minore | riduzione molto più lenta |

L'SDK non usa i primi due, il terzo per somme normali. **Consiglio:** correggere `vslidedown`, che un compilatore può generare, e documentare gli altri.

### D9. Protezioni software dell'SDK che non sembrano più servire

`spatz_fpu_fence.h`, `spatz_vld_fence.h` e `spatz_vst_fence.h` aggirano bug dello Spatz. Con la patch i test ONNX danno gli stessi risultati anche senza.
Il blocco dietro alla protezione delle store non è mai stato riprodotto, nemmeno sull'originale. **Consiglio:** toglierle solo dopo aver adottato
`spatz.patch`, una alla volta.

## 9. Sospetti, non dimostrati

Non sono patch e non vanno contati come bug.

- **`tcdm64_to_dual_tcdm32.sv`**, solo con `SPATZ_RVD=1`: le due metà di un accesso possono essere accettate in momenti diversi, e quella già accettata
  viene mandata di nuovo
- **`floo_reduction_sync.sv:42`**: le risposte di un multicast stretto e di uno largo, con stessa sorgente e stessa maschera, potrebbero essere unite
- **`idma_nd_midend.sv`**: un trasferimento 2D con 0 ripetizioni copia una riga, perché 0 significa "dimensione spenta". Il software non deve programmarlo
- **`crt0.S`**: solo il core 0 azzera la memoria `.bss` comune, mentre gli altri tile potrebbero già lavorare
- **`snitch`**: ignora il rifiuto del decoder Spatz. Un'istruzione rifiutata, per esempio `vle64`, sparisce senza eccezione
- **Store con indici ripetuti**: l'ordine non è garantito
- **`widen_fp32_to_fp64`**: ha lo stesso difetto di SP6, ma con `SPATZ_RVD=0` non si usa
- **Snitch**: un'atomica non allineata segnala la causa 4 invece di 6; un salto a un indirizzo non allineato non dà eccezione; un CSR che non esiste si legge 0
- **cv32e40px**: un'atomica non allineata viene divisa in due accessi invece di dare eccezione; i risultati FP16 hanno tutti 1 nella metà alta del registro
- **RedMulE, `SOFT_CLEAR` = 2** durante un lavoro: non analizzato
- **RedMulE legge blocchi interi**, quindi anche oltre la fine di W e Y: con una matrice in fondo alla L1 può uscire dalla memoria

## 10. Controllato, e non è un bug

### Rete e iDMA
- Tabelle della rete per mesh 2x2, 4x4, 8x8 e 16x16: indirizzi, identificativi, porte L2, maschere. Controllate con uno script
- iDMA: divisione a 4 KiB, indirizzi non allineati, passi 2D, ultimo dato, contropressione. Simulati in `tb_idma_zero`, senza errori con lunghezze
  diverse da zero
- Segnali non pilotati segnalati da SpyGlass in `obi_atop_resolver`, `hci_router`, `hci_interfaces`, `floo_nw_router`: nessuno li legge nella
  configurazione di MAGIA
- FIFO dei metadati in `floo_reduction_unit`: ignorano "pieno", ma contengono al massimo i 2 elementi che possono tenere
- Un accesso largo alla L1 finisce solo quando tutti i suoi banchi hanno accettato; la porta a priorità bassa non resta ferma per sempre

### Tile
- `core_data_demux`: ordine delle risposte e atomiche stabili
- `lr.w` del core di controllo: il decoder non la manda come scrittura, quindi M2 non lo riguarda
- `sc.w` attraverso AXI: l'esito torna 0/1, e l'inversione di `amoand` è fatta da entrambi i lati
- Bit degli eventi, registri di controllo di cluster e Spatz, posizione degli stack: software e hardware sono d'accordo
- Tile senza Spatz o senza cluster: porte ed eventi sono chiusi correttamente

### Cache, sincronizzazione e debug
- Cache istruzioni nelle tre configurazioni di MAGIA: `tb_icache` con letture casuali, sostituzioni, zone senza cache e 8 porte. Dati giusti, nessun blocco
- Event Unit: un evento che arriva nel ciclo della cancellazione resta; un evento mentre il core si addormenta lo sveglia
- Barriere, mutex e mailbox: una sola operazione alla volta, letti per intero
- Attraversamento di clock del debug: reset e svuotamento di entrambi i lati

### Core
- `spatz_vlsu.sv`, `spatz_decoder.sv`, `control_mvp.sv`, segnali non pilotati segnalati da SpyGlass: falsi allarmi, nessuno li legge o sono pilotati altrove
- `cv32e40px_cs_registers.sv:920`, `case` senza default: ogni uscita ha già un valore iniziale, nessun latch
- Load con indice che scambia la maschera per un indice: non può succedere, le richieste partono solo nello stato giusto
- Operazioni logiche tra maschere oltre `vl`: permesse dallo standard
- **RedMulE**: con più lavori in coda STATUS vale 0 per qualche ciclo tra uno e l'altro. Si aspettano gli eventi, non STATUS
- **RedMulE**: un risultato -0 può uscire come +0. Numericamente è uguale
- **`hwpe-stream`**: nessun bug trovato

## 11. Note per chi usa MAGIA

- **Mesh 32x32:** non si può usare. Le sue tabelle hanno ancora la mappa vecchia. Il README dice fino a 16x16
- **Dimensione della mesh nel software:** `magia_utils.h` è fermo a 4x4 e `magia_tile_utils.h` a 32 tile. Con altre dimensioni vanno cambiati insieme a
  `magia_pkg.sv`
- **iDMA oltre 64 KiB:** `idma_mm_utils.h` prende la dimensione a 16 bit e la taglia senza avvisare
- **Debug di un tile spento:** l'accesso non finisce mai. Il debugger deve mandare `dmihardreset`

## 12. Cosa non è stato controllato

- Sintesi, area e timing delle patch. I punti da guardare sono I4 (abilitazione del clock) e NOC-2 (logica davanti alla ALU)
- Alberi di FractalSync oltre 8x8
- Attraversamento di clock con due clock veri
- `axi`, `common_cells`, `hwpe-stream`, `register_interface`: letto solo come MAGIA li usa
- `redundancy_cells` e `apb`: compilati ma non usati da MAGIA
- `fpnew`: visto solo dall'esterno, attraverso i core. Vedi D10
- RedMulE: interfaccia XIF, flussi tra tile, riordino, matrici di processori di altre dimensioni
- Spatz con `SPATZ_RVD=1`, che non è la configurazione di default
- Aree non studiate a fondo: arbitro interno di `hci`, controllori DFT, celle tecnologiche
- Le prove dei core e di RedMulE sono a livello di blocco; sul tile e sulla mesh intera sono passate le regressioni della sezione 3
