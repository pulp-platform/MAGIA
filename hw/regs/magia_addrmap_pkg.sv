// Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
// Solderpad Hardware License, Version 0.51, see http://solderpad.org/licenses/SHL-0.51 for details.
// SPDX-License-Identifier: SHL-0.51

package magia_addrmap_pkg;


localparam longint unsigned MAGIA_BASE_ADDR = 64'h00000000;
localparam longint unsigned MAGIA_SIZE      = 64'h100000000;


localparam longint unsigned MAGIA_LOCAL_BASE_ADDR = 64'h00000000;
localparam longint unsigned MAGIA_LOCAL_SIZE      = 64'h00200000;


localparam longint unsigned MAGIA_LOCAL_L1_BASE_ADDR = 64'h00000000;
localparam longint unsigned MAGIA_LOCAL_L1_SIZE      = 64'h000F0000;


localparam longint unsigned MAGIA_LOCAL_STACK_BASE_ADDR = 64'h000F0000;
localparam longint unsigned MAGIA_LOCAL_STACK_SIZE      = 64'h00010000;


localparam longint unsigned MAGIA_LOCAL_RESERVED_LOW_BASE_ADDR = 64'h00100000;
localparam longint unsigned MAGIA_LOCAL_RESERVED_LOW_SIZE      = 64'h00080000;


localparam longint unsigned MAGIA_LOCAL_IDMA_CTRL_BASE_ADDR = 64'h00180000;
localparam longint unsigned MAGIA_LOCAL_IDMA_CTRL_SIZE      = 64'h00000400;


localparam longint unsigned MAGIA_LOCAL_HCI_CTRL_BASE_ADDR = 64'h00181000;
localparam longint unsigned MAGIA_LOCAL_HCI_CTRL_SIZE      = 64'h00000040;


localparam longint unsigned MAGIA_LOCAL_CLUSTER_CTRL_BASE_ADDR = 64'h00190000;
localparam longint unsigned MAGIA_LOCAL_CLUSTER_CTRL_SIZE      = 64'h00000080;


localparam longint unsigned MAGIA_LOCAL_SPATZ_CTRL_BASE_ADDR = 64'h00191000;
localparam longint unsigned MAGIA_LOCAL_SPATZ_CTRL_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_LOCAL_REDMULE_CTRL_BASE_ADDR = 64'h00192000;
localparam longint unsigned MAGIA_LOCAL_REDMULE_CTRL_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_LOCAL_EU_BASE_ADDR = 64'h001A0000;
localparam longint unsigned MAGIA_LOCAL_EU_SIZE      = 64'h00001000;


localparam longint unsigned MAGIA_LOCAL_CLUSTER_EU_DIRECT_BASE_ADDR = 64'h001A1000;
localparam longint unsigned MAGIA_LOCAL_CLUSTER_EU_DIRECT_SIZE      = 64'h00001000;


localparam longint unsigned MAGIA_LOCAL_CLUSTER_EU_BASE_ADDR = 64'h001A2000;
localparam longint unsigned MAGIA_LOCAL_CLUSTER_EU_SIZE      = 64'h00001000;


localparam longint unsigned MAGIA_LOCAL_COLL_CTRL_BASE_ADDR = 64'h001A3000;
localparam longint unsigned MAGIA_LOCAL_COLL_CTRL_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_LOCAL_FSYNC_CTRL_BASE_ADDR = 64'h001A4000;
localparam longint unsigned MAGIA_LOCAL_FSYNC_CTRL_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_LOCAL_IOMMU_BASE_ADDR = 64'h001B0000;
localparam longint unsigned MAGIA_LOCAL_IOMMU_SIZE      = 64'h00010000;


localparam longint unsigned MAGIA_LOCAL_SPATZ_BOOTROM_BASE_ADDR = 64'h001C0000;
localparam longint unsigned MAGIA_LOCAL_SPATZ_BOOTROM_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_LOCAL_RESERVED_HIGH_BASE_ADDR = 64'h001C0100;
localparam longint unsigned MAGIA_LOCAL_RESERVED_HIGH_SIZE      = 64'h0003FF00;


localparam longint unsigned MAGIA_TILE_BASE_ADDR = 64'h20000000;
localparam longint unsigned MAGIA_TILE_SIZE      = 64'h00200000;


localparam longint unsigned MAGIA_TILE_L1_BASE_ADDR = 64'h20000000;
localparam longint unsigned MAGIA_TILE_L1_SIZE      = 64'h000F0000;


localparam longint unsigned MAGIA_TILE_STACK_BASE_ADDR = 64'h200F0000;
localparam longint unsigned MAGIA_TILE_STACK_SIZE      = 64'h00010000;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_BASE_ADDR = 64'h20100000;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_SIZE      = 64'h00000018;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_CLK_GATE_BASE_ADDR = 64'h20100000;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_CLK_GATE_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_CC_BASE_ADDR = 64'h20100004;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_CC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_SC_BASE_ADDR = 64'h20100008;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_SC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_PC_BASE_ADDR = 64'h2010000C;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_CRT0_PC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_FETCH_EN_BASE_ADDR = 64'h20100010;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_FETCH_EN_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_TILE_CTRL_EOC_BASE_ADDR = 64'h20100014;
localparam longint unsigned MAGIA_TILE_TILE_CTRL_EOC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_MAILBOX_BASE_ADDR = 64'h20110000;
localparam longint unsigned MAGIA_TILE_MAILBOX_SIZE      = 64'h00000100;


localparam longint unsigned MAGIA_TILE_COLL_PAGE_BASE_ADDR = 64'h20111000;
localparam longint unsigned MAGIA_TILE_COLL_PAGE_SIZE      = 64'h00001000;


localparam longint unsigned MAGIA_TILE_DEBUG_BASE_ADDR = 64'h20120000;
localparam longint unsigned MAGIA_TILE_DEBUG_SIZE      = 64'h00001000;


localparam longint unsigned MAGIA_TILE_PRINT_ADDR_BASE_ADDR = 64'h20121000;
localparam longint unsigned MAGIA_TILE_PRINT_ADDR_SIZE      = 64'h00000028;


localparam longint unsigned MAGIA_TILE_PRINT_ADDR_CC_BASE_ADDR = 64'h20121000;
localparam longint unsigned MAGIA_TILE_PRINT_ADDR_CC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_PRINT_ADDR_SC_BASE_ADDR = 64'h20121004;
localparam longint unsigned MAGIA_TILE_PRINT_ADDR_SC_SIZE      = 64'h00000004;


localparam longint unsigned MAGIA_TILE_PRINT_ADDR_PC_BASE_ADDR = 64'h20121008;
localparam longint unsigned MAGIA_TILE_PRINT_ADDR_PC_SIZE      = 64'h00000020;


localparam longint unsigned MAGIA_TILE_RESERVED_BASE_ADDR = 64'h20130000;
localparam longint unsigned MAGIA_TILE_RESERVED_SIZE      = 64'h000D0000;


localparam longint unsigned MAGIA_L2_BASE_ADDR = 64'h80000000;
localparam longint unsigned MAGIA_L2_SIZE      = 64'h80000000;


endpackage;
