# MAGIA
[![License](https://img.shields.io/badge/license-Apache--2.0-green)](LICENSE.APACHE)
[![SHL-0.51 license](https://img.shields.io/badge/license-SHL--0.51-green)](LICENSE.SHL)

This repo contains MAGIA (**M**esh **A**rchitecture for **G**enerative **I**ntelligence **A**cceleration), an open-source large-scale accelerator designed for Generative Artificial Intelligence (GenAI). MAGIA is a network of tiles that have at their heart [RedMulE](https://github.com/pulp-platform/redmule) for General Matrix Multiply (GeMM) acceleration, [iDMA](https://github.com/pulp-platform/iDMA) for fast and efficient data movement, [Spatz Core Complex (Spatz CC)](https://github.com/pulp-platform/spatz) for vector workloads acceleration, a [PULP cluster](https://github.com/FondazioneChipsIT/cv32e40px) of 8 RISC-V cores for data-parallel workloads, and an L1 scratchpad memory (SPM). Tiles are connected to a mesh Network-on-Chip (NoC) - [FlooNoC](https://github.com/pulp-platform/FlooNoC) - used for communication, and a dedicated network for synchronization - [FractalSync](https://github.com/VictorIsachi/fractal_sync). Each tile is equipped with an [Event Unit](https://github.com/pulp-platform/event_unit_flex) for tile synchronization and event aggregation. MAGIA is designed to support matrices of sizes that vary by orders of magnitude, and also sparse matrix multiplication.

MAGIA is developed as part of the [PULP (Parallel Ultra-Low Power)](https://pulp-platform.org/) project, a joint effort between ETH Zurich and the University of Bologna.

## ⭐ Getting Started

### Pre-requisites

MAGIA uses [bender](https://github.com/pulp-platform/bender) to manage its dependencies and to automatically generate compilation scripts.

We use a virtual python environment which requires python>=3.6.8. To *create the envrionment* use (`MAGIA` folder):

```bash
make python_venv
```

By default, the `python` in your `$PATH` is used. You can specify the version by optionally exporting the `BASE_PYTHON` environment variable.

### Simulation

The following *optional* parameters can be specified:


`mesh_dv`: **0**|**1** (**Default**: 1). 0 simulation of a single tile; 1 simulation of the entire mesh.

`fast_sim`: **0**|**1** (**Default**: 0). 0 simulation that tracks signals (for debugging); 1 faster simulation that does not track signals.

`gui`: **0**|**1** (**Default**: 0). 0 simulation without GUI; 1 simulation with GUI.

`fsync`: **0**|**1** (**Default**: 0). 1 builds the FractalSync network (`MAGIA_FSYNC`).

`atomics`: **0**|**1** (**Default**: 1). 1 gives the control core the RV32A atomics (`MAGIA_ATOMICS`) and compiles the software with `-march=...a...`; the PULP cluster cores never have them.


**Instructions to build HW/SW and run simulations**:

**1)** Setup the *environment* (`MAGIA` folder):
```bash
source setup_env.sh
```
**2)** Install *python dependencies* (`MAGIA` folder):
```bash
make python_deps
```
**3)** Download *Bender* (`MAGIA` folder):
```bash
make bender
```
Remember to export the bender binary to your `PATH` variable.
**4)** Clone the *dependencies* and generate the *compilation script* (`MAGIA` folder):
```bash
make vsim-scripts > vsim-scripts.log <mesh_dv>
```
**5)** *Build* the hardware (`MAGIA` folder):
```bash
make build-hw > build-hw.log <mesh_dv> <fast_sim>
```
**6)** *Compile* the test code (`MAGIA` folder):
```bash
make all <test> <mesh_dv>
```
**7)** *Run* test (`MAGIA` folder):
```bash
make run <test> <gui> <mesh_dv> <fast_sim>
```

**Full example**:
```bash
make python_venv
source setup_env.sh
make python_deps
make bender
make vsim-scripts > vsim-scripts.log 
make build-hw > build-hw.log fast_sim=1
make all test=fsync_test
make run test=fsync_test
```

### Simulation with Verilator

MAGIA can also be simulated with [Verilator](https://verilator.org) instead of
QuestaSim. The flow is independent of the `vsim` one above: it has its own
targets, its own build directory, `verilator/build`, and needs no
`build-hw`/`vsim-scripts` step.

`mesh_dv` picks the model, as in the Questa flow:

- `mesh_dv=1` builds the mesh (`magia_tb`) **hierarchically**: the tile is
  compiled once into a separate library (`magia_tile_hier`) and instantiated
  for every tile, instead of being flattened. This keeps the build tractable.
- `mesh_dv=0` builds the standalone tile (`magia_tile_tb`).

`verilator/build` holds one model at a time, whatever the options: `config.stamp` in it says which
(`top`, `mesh_dv`, defines), and building the other testbench replaces the model.

The following *optional* parameters can be specified:

`VERILATOR_JOBS`: **N** (**Default**: 4). Parallelism used to *build* the model.
Unrelated to simulation speed.

`VERILATOR_THREADS`: **N** (**Default**: 1). Threads the *simulation itself* runs on. See
the note below before changing it.

`VERILATOR_FST`: **&lt;file&gt;** (**Default**: empty). Dump a waveform to this file.

**Instructions to build and run a Verilator simulation**:

**1)** *Build* the model (`MAGIA` folder):
```bash
make verilate mesh_dv=1 VERILATOR_JOBS=16
```
**2)** *Compile and run* a test (`MAGIA` folder):
```bash
make verilate-run mesh_dv=1 test=inter_l1_test
```
Step **1** is *required at least once*: `verilate-run` compiles the test but
never the model — it runs the model already built for that `mesh_dv`,
and errors out if there is none.
**After changing the RTL, re-run `make verilate` yourself**, or you will keep simulating the old model.

**Full example**:
```bash
source setup_env.sh
make verilate mesh_dv=1 VERILATOR_JOBS=16
make verilate-run mesh_dv=1 test=inter_l1_test
```

Other targets: `verilate-gen` (code generation only), `verilate-build` (native
compile only), `verilate-check-hierarchy` (asserts the model really links the
tile library instead of inlining it), and `clean-verilate`.

#### Single tile

`mesh_dv=0` builds the standalone tile (`magia_tile_tb`) and runs the same tile
tests as the Questa flow (`make run mesh_dv=0`):

```bash
make verilate mesh_dv=0 VERILATOR_JOBS=16
make verilate-run mesh_dv=0 test=hello_world
```

#### Waveforms (FST)

The model is **always** built with tracing compiled in, so no rebuild is needed
to capture a waveform. Dumping is off until a run asks for it, and a run that
does not ask pays nothing beyond a larger binary:

```bash
make verilate-run mesh_dv=1 test=inter_l1_test VERILATOR_FST=dump.fst
```

The file is written in the test's build directory. Waveforms include the
internals of every tile.

`Ctrl-C` (or `SIGTERM`) stops the run at the next time step and still closes
the FST, so an interrupted run leaves a waveform you can open.

#### Multithreaded simulation (experimental)

`VERILATOR_THREADS=8` runs the model on 8 threads:

```bash
make verilate mesh_dv=1 VERILATOR_JOBS=16 VERILATOR_THREADS=8
make verilate-run mesh_dv=1 test=inter_l1_test
```

`VERILATOR_THREADS` is compiled *into* the model, so it belongs on `verilate`
only — passing it to `verilate-run` does nothing, and does not rebuild anything.
To change the thread count, re-run `make verilate` with the new value.

**This is experimental and only partially tested.** What is actually known:

- `VERILATOR_THREADS=8` halved `inter_l1_test` (132 s → 66 s, same result, same
  `$finish` time). Only that one test was checked, once.
- `VERILATOR_THREADS=4` **segfaults at time zero**, deterministically, in an
  `eval_initial` coroutine — from a clean build, same flags but the count.

## ⚙️ Architecture

![MAGIA mesh and tile](doc/MAGIA_v4.svg)

### Tile
The central piece of the architecture is the MAGIA tile containing a GeMM accelerator, a Vector Processor, a DMA engine, a PULP cluster of RISC-V cores, a multi-banked L1 SPM, an Event Unit, and a lightweight control core. The L1 features interleaved memory banks that compose the Tightly-Coupled Data Memory (TCDM). Each tile has access to the global L2 and to a subset of other tiles' L1, accessing the latter via on-chip remote direct memory access (RDMA). Inter-tile and global communication is carried out through AXI-based narrow (32-bit) and wide (256-bit) NoC channels in [FlooNoC](https://github.com/pulp-platform/FlooNoC). External tiles access the L1 through an OpenBus Interface ([OBI](https://github.com/pulp-platform/obi)) XBAR, the control core through its own HCI port.

Each tile is controlled by a [CV32E40PX](https://github.com/FondazioneChipsIT/cv32e40px) main core. Control of iDMA, RedMulE, FractalSync, Spatz CC, and the PULP cluster follows a memory-mapped model, with the Event Unit handling event aggregation for system control.

`magia_tile` wraps `magia_isle` (cores, accelerators, L1, crossbars and Event Unit) with the FlooNoC network interface and router. What a tile contains is set by its `TileCfg` (`magia_tile_cfg_t` in `hw/mesh/magia_pkg.sv`).

#### PULP Cluster
Each tile embeds a cluster of `TileCfg.Cluster.NumCores` (8 by default) [CV32E40PX](https://github.com/FondazioneChipsIT/cv32e40px) cores. Cluster cores share a Snitch instruction cache with an AXI refill path to L2; each core reaches the tile's L1, stack and reserved region through its own HCI port and everything else (accelerator registers, `PULP_CTRL`, remote memory) through its own OBI master port into the tile crossbar. The cluster has its own [Event Unit](https://github.com/pulp-platform/event_unit_flex), separate from the main core's, with a dispatch FIFO, hardware barriers and a hardware mutex. The main core dispatches a task to cluster core 0 through the `PULP_CTRL` register block (`0x1740`); core 0 can then spread it over the other cores through the cluster Event Unit. When the task ends, `PULP_CTRL` raises EU bit 12 on the main core's Event Unit.

### Mesh
Replicating the MAGIA tile, we scale up to a two-dimensional (2D) mesh of compute tiles. Each tile takes its `TileCfg` from the `TILE_CFGS` parameter of `magia` (`HOMO_TILE_CFGS` by default). The NoC allows access to the global west-side L2 through row-side interfaces, while tiles exchange traffic through FlooNoC router. The mesh uses XY routing and carries both AXI narrow channels (32-bit) and AXI wide channels (256-bit), with protocol conversion handled by per-tile Network Interfaces (NIs).

Rendez-vous among tiles are managed through the FractalSync (FS) mechanism and the dedicated network.

#### Collective Operations
Beyond point-to-point traffic, the routers also implement **collective** operations in hardware: a single transaction can be replicated towards a whole row, column, or the entire mesh (multicast/broadcast), and many transactions can be aggregated on their way to a single destination (reduction, barrier).

Two extra fields on the AXI `user` channel tag a transaction as collective:
```sv
typedef struct packed {
    logic [31:0] collective_mask;  // which tiles take part
    logic [3:0]  collective_op;    // what the routers do with the flits
} axi_user_t;
```
`collective_op` alone decides whether a transaction is collective. `UNICAST` (`0`) means
ordinary point-to-point traffic, and the FlooNoC NI (`chimney`) then **forces the mask to zero**
regardless of what software wrote. So setting a mask without setting an opcode has no effect.
Other available opcodes are: `MULTICAST` (1), `LSBAND` (2, used as a barrier), `FP_ADD`/`FP_MUL`/`FP_MIN`/
`FP_MAX` (3-6), `INT_ADD`/`INT_MUL` (7-8), `INT_MINS`/`INT_MINU`/`INT_MAXS`/`INT_MAXU`
(9-12).

MAGIA configures FlooNoC so that each address region - associated to a tile in the System Address Map (SAM) - is identified by an `x_id` and `y_id` with the corresponding masks:

```sv
// One entry of CollectiveSam (2x2 mesh)
'{
  idx: '{
      id:     '{x: 3, y: 1, port_id: 0},
      mask_x: '{ offset: 21, len: 1, base_id: 2},
      mask_y: '{ offset: 22, len: 1, base_id: 0}
      },
  start_addr: 32'h20600000,
  end_addr:   32'h20800000}
}  // MagiaTileX1Y1
```
`mask_x`/`mask_y` come with the following structure:
| Field | Meaning | Value for a MAGIA mesh |
|---|---|---|
| `offset` | Position of the field in the address / mask word | `x` at 21; `y` directly above it |
| `len`    | Width of the field | 1 for 2x2, 2 for 4x4, 4 for 16x16 |
| `base_id`| Mesh coordinate of tile (0,0) | `base_id` is non-zero for the `x` coordinate because we add an offset to the `x_id` of each MAGIA tile. This offset is required to exclude the memory tiles from the collective operations. More details can be found in  https://doi.org/10.48550/arXiv.2603.26438.|

Routing is ordinary XY with one addition: every bit **set** in
`collective_mask` is a *don't care* on the corresponding destination ID. A
router forwards a flit to every output whose coordinate matches the destination ID on the
bits that are not masked:

Example on a 4x4 mesh - two masked `x` bits and one masked `y` bit give 4 x 2 = 8 destinations:

```text
DEST_ID = (X_ID, Y_ID) = (01, 00)
MASK    = (MASK_X, MASK_Y) = (11, 10)

DEST_ID[0] = (00, 00)    DEST_ID[4] = (10, 00)
DEST_ID[1] = (00, 10)    DEST_ID[5] = (10, 10)
DEST_ID[2] = (01, 00)    DEST_ID[6] = (11, 00)
DEST_ID[3] = (01, 10)    DEST_ID[7] = (11, 10)
```

An all-zero mask is plain unicast; masking the `x` field gives a row multicast, the `y` field a
column, both a broadcast. Reductions use the same mask: the
router derives the set of contributors it must wait for and merges their flits as they
converge on the destination.


### Memory map
The single source of the map is [hw/rdl/magia_addrmap.rdl](hw/rdl/magia_addrmap.rdl). `make rdl` generates from it the SystemVerilog package used by the RTL (`hw/regs/magia_addrmap_pkg.sv`), the C header used by the software (`sw/utils/magia_addrmap.h`) and, from the other files of `hw/rdl/`, the register blocks of the Spatz, cluster and collective control units. `make noc` generates the FlooNoC packages of the meshes from `hw/mesh/noc_configs/`.

- `tile_base = 0x2000_0000 + tile_id * 0x0020_0000`

Local region: the same addresses in every tile, each tile reaches its own copy and no other tile can:

| Region            | Range                     | Notes |
|-------------------|---------------------------|-------|
| *L1 alias*        | `0x0000_0000-0x000E_FFFF` | The tile's own L1 |
| *Stack*           | `0x000F_0000-0x000F_FFFF` | Top 64 KiB of the TCDM, reachable only here |
| *iDMA CTRL*       | `0x0018_0000-0x0018_03FF` | |
| *HCI CTRL*        | `0x0018_1000-0x0018_103F` | |
| *Cluster CTRL*    | `0x0019_0000-0x0019_007F` | |
| *Spatz CTRL*      | `0x0019_1000-0x0019_10FF` | |
| *RedMulE CTRL*    | `0x0019_2000-0x0019_20FF` | |
| *Ctrl-core Event Unit*          | `0x001A_0000-0x001A_0FFF` | |
| *Cluster Event Unit (direct)*   | `0x001A_1000-0x001A_1FFF` | Only from the cluster cores |
| *Cluster Event Unit (SoC-side)* | `0x001A_2000-0x001A_2FFF` | |
| *Collective CTRL* | `0x001A_3000-0x001A_30FF` | |
| *FractalSync CTRL*| `0x001A_4000-0x001A_40FF` | |
| *IOMMU*           | `0x001B_0000-0x001B_FFFF` | Reserved, not implemented |
| *Spatz BootROM*   | `0x001C_0000-0x001C_00FF` | |

Global region, the same addresses from everywhere:

| Region             | Range                                      | Notes |
|--------------------|--------------------------------------------|-------|
| *L1*               | `tile_base + 0x00_0000 ... 0x0E_FFFF`      | Reachable by every tile; the top 4 KiB receive the narrow collectives |
| *Stack*            | `tile_base + 0x0F_0000 ... 0x0F_FFFF`      | Blocked, for the tile itself too |
| *Tile control*     | `tile_base + 0x10_0000 ... 0x10_0017`      | Clock gate, boot addresses, fetch enable, end of computation (below) |
| *Mailbox*          | `tile_base + 0x11_0000 ... 0x11_00FF`      | Its receive interrupt is event 30 of the control-core Event Unit |
| *Collective page*  | `tile_base + 0x11_1000 ... 0x11_1FFF`      | Narrow collective writes only |
| *Debug module*     | `tile_base + 0x12_0000 ... 0x12_0FFF`      | RISC-V debug module of the tile (below) |
| *Print addresses*  | `tile_base + 0x12_1000 ... 0x12_1027`      | Where each core prints (below) |
| *L2*               | `0x8000_0000-0xFFFF_FFFF`                  | |
| *Instructions*     | `0x8C00_0000-0x8C00_7FFF`                  | Instruction sub-region inside L2 |

Every other address is answered with an error, and in simulation it stops the test. This includes the holes between the registers of a unit, except in RedMulE and in the Event Units, which decode their own registers. The accelerators and the iDMA reach the L1 without an address check: an address outside it wraps into the L1 and only a simulation assertion reports it. The vector loads and stores of Spatz are not checked at all, so software must keep them inside the L1 of its tile. The tile windows must end below the L2, so the map holds up to 16x16 tiles.

The global registers of a tile ([hw/rdl/magia_tile_ctrl.rdl](hw/rdl/magia_tile_ctrl.rdl)) are reachable from every tile, the tile itself included, with 32-bit accesses of the cores (not from the iDMA, not with atomics). After reset they change nothing: the testbench pins still boot the control cores.

| Offset      | Register   | Reset         | Behaviour |
|-------------|------------|---------------|-----------|
| `0x10_0000` | CLK_GATE   | `0`           | Bit 0: 1 stops the clock of the isle, once its open transactions are over; the router and these registers keep running. Bit 1 (read only): the isle is stopped |
| `0x10_0004` | CRT0_CC    | `0x8C00_0080` | Boot address of the control core |
| `0x10_0008` | CRT0_SC    | `0`           | Boot address of Spatz, loaded into its TASKBIN |
| `0x10_000C` | CRT0_PC    | `0x8C00_0080` | Boot address of the PULP cluster, loaded into its BINARY |
| `0x10_0010` | FETCH_EN   | `0`           | Bit 0 control core, 1 Spatz, 2 cluster: a change from 0 to 1 starts it from its CRT0, unless its tile already started it. Writing 0 does not stop a core |
| `0x10_0014` | EOC        | `0`           | Same bits. Writing 1 sets a bit, the end of a task sets those of Spatz and of the cluster; writing 1 to the same bit of FETCH_EN clears it |
| `0x12_1000` | PRINT_ADDR | `0xFFFF_0004` | One word for each core: control core, Spatz, then the cluster cores. Storage for the software, the hardware does not use it |

An access to a stopped isle gets an error, and what the isle was about to send waits. Stop only a tile that is not waiting in a FractalSync barrier or in a collective operation, because its answer would be lost. While the isle is stopped only the last value of FETCH_EN counts, and it takes effect when the isle starts again.

Each tile has a RISC-V debug module ([riscv-dbg](https://github.com/pulp-platform/riscv-dbg)) in its debug slot. It halts, inspects and resumes the control core (hart 0 of the debug module) and the cores of the PULP cluster (hart `4 + n` for core `n`). The debugger reaches it through JTAG: the TAPs of the tiles are chained from tile 0, next to TDI, to the last tile, next to TDO, each with a 5-bit instruction register.

- Memory is accessed through a halted core (program buffer): the system bus access of the debug module answers with an error.
- A core halted while it sleeps in `cv.elw` reports `ebreak` as the cause in `dcsr` (CV32E40PX behavior).
- The debug module does not reset the tile (`ndmreset` is not connected). The harts of a stopped isle, those not started yet and harts 1 to 3, which have no core, are reported as unavailable.
- Software breakpoints are not reliable: `fence.i` does not flush the instruction caches, which may still hold the old instruction. Use the hardware trigger of the core or the single step.
- Select a hart with a write of `dmcontrol` before the write that resumes it: `riscv-dbg` loses a resume that also changes the hart.
- Spatz is not a hart of the debug module, because its core has a fixed debug address.
- The cluster cores are debugged only when their hart ids are below 1024 (up to 8x8 tiles with 8 cores) and both their number and the first of them are multiples of 4, as the debug ROM requires.

Software/test utility addresses (used by SW runtime and testbench VIP):

| Region            | Address                                    | Notes |
|-------------------|--------------------------------------------|-------|
| *Test End*        | `0xCCFF_0000`                              | Exit code location used by SW runtime/tests |
| *Test Debugger*   | `0xCCFE_0000 ... 0xCCFE_0007`              | Request to the JTAG debugger of the testbench (`magia_jtag_vip.sv`), written by `debug_test` |
| *String (utoa)*   | `0x000F_0000`                              | String scratch location (`STACK_START + STR_OFFSET`) |
| *Print (stderr)*  | `0xFFFF_0000`                              | Memory-mapped stderr sink in simulation VIP |
| *Print (stdio)*   | `0xFFFF_0004`                              | Memory-mapped stdio sink in simulation VIP |
| *Synch.*          | `tile_base + 0x000E_E000`                  | Top 4 KiB of the usable L1 (`L1_BASE + SYNC_OFFSET`) |

## 🖥️ Programming model
The flow is memory-mapped (MM): software configures and starts accelerators by writing control registers in each tile address space.

- Execution model: SPMD over tiles, with `mhartid` selecting `tile_base = 0x2000_0000 + mhartid * 0x0020_0000`.
- Control path: the control core (CV32E40PX) accesses RedMulE, iDMA, FractalSync, Event Unit, and Spatz control registers via MMIO.
- Data path: iDMA moves data between L1 and external memory, while compute engines consume/produce data in L1.
- Synchronization: Event Unit and FractalSync provide interrupt/event and barrier mechanisms for inter-tile coordination.

Software APIs for MM control are under `sw/utils/` (for example `redmule_mm_utils.h`, `idma_mm_utils.h`, `fsync_mm_api.h`, `magia_spatz_utils.h` and `event_unit_utils.h`).
For Spatz Core Complex programming flow (runtime handshake, task loading, and execution model), see [spatz/README.md](spatz/README.md).


### Collective Operations
MAGIA supports collectives on both the narrow and the wide FlooNoC channel, through two
independent programming paths.

#### Wide channel
The wide channel is used exclusively by the iDMA. Only multicast and broadcast are
supported here; the typical use is pushing one tile's L1 buffer into every other tile's L1.
Mask and opcode live in the iDMA's own registers, not in the tile CSRs, and are set for you
by `collective(..)` in [idma_mm_utils.h](sw/utils/idma_mm_utils.h):

```c
printf("Multicast over the row...\n");
uint32_t transfer_id_1 = collective(dst_addr, broad_addr, len, gen_collective_mask(ROW), MULTICAST);
dma_wait(transfer_id_1);   // poll for completion
```

#### Narrow channel
The narrow channel can be used to issue barrier, reduce and multicast transactions. Before issuing a collective over the narrow channel two tile CRSs must be properly configured:

| Register | Address | Meaning |
|---|---|---|
| `COLLECTIVE_MASK` | `0x001A_3000` | *Which* tiles take part |
| `COLLECTIVE_OP`   | `0x001A_3004` | *What* the routers do with the flits |

A store is then tagged collective if it is written to the collective page of a tile (`tile_base + 0x11_1000`, 4 KiB). Each destination finds the word in its own L1, at offset `0x0E_F000` plus the offset in the page. Reading the page, or writing it with `UNICAST` set, is an error. The APIs required to configure and use collective transactions over the narrow channel can be found in [magia_coll_utils.h](sw/utils/magia_coll_utils.h).

**Programming flow**
1. `set_collective_mask()` to set the `COLLECTIVE_MASK` register
2. `set_collective_op()` to set the `COLLECTIVE_OP` register
3. A store at `NARROW_COLL_PAGE_ADDR(tile, offset)` starts the collective; the data is read at `NARROW_COLL_L1_ADDR(own_tile, offset)`

### PULP Cluster programming flow
The PULP cluster uses a bare-metal, two-level dispatch model. The cluster binary is compiled as a position-independent ELF (origin `0x0`), converted to a flat binary, and embedded in the CV32 ELF as a byte array in the `.pulp_binary` section (see `sw/kernel_pulp/`).

**Main core → cluster core 0** (`sw/utils/cluster_utils.h`, `sw/utils/magia_pulp_utils.h`):

1. `cluster_boot(binary_start)` — writes `PULP_BINARY`, sets `PULP_FETCH_EN`, polls `PULP_READY` until all cluster cores have booted.
2. `cluster_arm_done_event()` — clears the CV32 Event Unit buffer and enables only EU bit 12 (cluster-done).
3. `cluster_dispatch_task(task_addr)` — writes `PULP_TASKBIN`/`PULP_DATA` and rings `PULP_START`; returns once core 0 has taken the task.
4. `cluster_wait_done_eu()` — the control core sleeps on a blocking Event Unit load (`cv.elw`) until EU bit 12 fires.

**Core 0 → the other cores** (`sw/utils/cluster_utils.h`): `pi_cl_team_fork(n, entry, arg)` runs `entry(arg)` on `n` cores through the cluster Event Unit and ends on a hardware barrier, as in the pulp-sdk API.

Cluster task sources live under `sw/tests/<test>/pulp_task/`. A test directory containing a `pulp_task/` subdirectory automatically triggers the dual-binary build flow in the Makefile.
## 🧰 Changing number of tiles
**Supported Mesh Configurations**: `2x2`, `4x4`, `8x8`, `16x16`, `32x32`

**Scripts**: The `num_cores` parameter in the `Makefile` specifies for how many core stack traces should be generated.

**Tests**  : The `MESH_X_TILES` and `MESH_Y_TILES` parameters in `sw/utils/magia_utils.h` adapt the software stack to the specific mesh configuration.

**RTL/TB** : The `N_TILES_X` and `N_TILES_Y` parameters in `hw/mesh/magia_pkg.sv` specifie the number of tiles and allows the derivation of the appropriate data and syncrhonization networks.

## 🧪Local testing
The [`run_regression.py`](scripts/run_regression.py) Python script builds the hardware and software and runs the tests listed in [`tests.yml`](sw/tests/tests.yml), for Questa and Verilator. It is invoked from the main directory of this repository:
```sh
scripts/run_regression.py --sim questa --fsync on --test general/hello_mesh      # one test
scripts/run_regression.py --sim all --fsync all --test all                       # everything
scripts/run_regression.py --sim all --fsync all --test all --list                # plan only
scripts/run_regression.py --sim verilator --fsync on --atomics on --test nsync   # atomics tests
```

`scripts/run_regression.py -h` lists every option.

## 🔏 License
MAGIA is an open-source project with a permissive license. All `software` sources are licensed under the Apache License 2.0 ([`LICENSE.APACHE`](LICENSE.APACHE)). All `hardware` sources are licensed under the Solderpad Hardware License 0.51 ([`LICENSE.SHL`](LICENSE.SHL)).

