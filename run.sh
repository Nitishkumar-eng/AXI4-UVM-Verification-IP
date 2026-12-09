#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
uvm_src="${UVM_HOME:-uvm-core}/src"
mkdir -p build
verilator-cli -MAKEFLAGS "CFG_CXXFLAGS_PCH_I=-include OPT_FAST=-O0" \
  --binary --timing --assert -j 2 -Wno-fatal --top-module top --Mdir build/obj \
  +define+UVM_NO_DPI "+incdir+$uvm_src" +incdir+vip "$uvm_src/uvm_pkg.sv" \
  vip/axi_if.sv vip/axi_pkg.sv example/ram.sv example/test_pkg.sv example/top.sv

build/obj/Vtop | tee build/smoke.log
grep -F 'writes=4 reads=4 words=22' build/smoke.log
grep -Eq 'UVM_ERROR *: *0$' build/smoke.log
grep -Eq 'UVM_FATAL *: *0$' build/smoke.log

# Deliberately flip bit zero of every returned word. Require exactly one
# byte mismatch per word and a normal end of test.
build/obj/Vtop +corrupt > build/corrupt.log
grep -F 'writes=4 reads=4 words=22' build/corrupt.log
grep -Eq 'UVM_ERROR *: *22$' build/corrupt.log
grep -Eq 'UVM_FATAL *: *0$' build/corrupt.log
test "$(grep -c 'DATA_MISMATCH.*addr=' build/corrupt.log)" -eq 22
echo "PASS: scoreboard detected all 22 corrupted words"
