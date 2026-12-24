# Shared by the leaf Makefiles of testnet/nodes. TEST network only.
# Needs BEES_ROOT (the project-bees clone, with PQC_encrypt in its ext/: tools/toolchain.sh) in the environment, and
# SILICA_COMPILER (the release compiler; its standard library sources are beside it, in ../stdlib) on the command line.
ifndef BEES_ROOT
$(error set BEES_ROOT to the project-bees clone)
endif
ifndef SILICA_COMPILER
$(error set SILICA_COMPILER to the release compiler binary)
endif
# BEES's tools/silica.mk takes SILICA_COMPILER only from the make command line: so it must be there, as build.sh does
ifneq ($(origin SILICA_COMPILER),command line)
$(error pass SILICA_COMPILER=... on the make command line (build.sh does); the environment is ignored by BEES's silica.mk)
endif
export BEES_ROOT
TESTNET := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
T := $(BEES_ROOT)/tools
SRC_T := $(BEES_ROOT)/src/tempus
# what a program is told when it starts: BEES's own role files for a TRUST node's keys and a TEMPUS test program's values
KEYS_ROLE := $(BEES_ROOT)/trials/n6_trust_pq/roles/keys.role
ARGS_ROLE := $(BEES_ROOT)/src/tempus_test/tempus_args.role
# the units a node's lib/ links to in BEES's src/, as BEES's trials do with tracked symbolic links (trials/c3_tempus_bridge,
# trials/t3_tempus_nodes); here they are made when the makefile is read, and ignored by git. PQC_encrypt's package and the
# standard library's units are linked by BEES's tools/pqc_trial.mk.
LNK_TRUST := trust/bees_pq_link.silica trust/bees_trust.atoms trust/bees_trust_frame.silica trust/bees_trust_guard.silica \
  trust/bees_trust_local.atoms trust/bees_trust_work.silica trust/dangerous_bees_pq_net.silica trust/dangerous_bees_trust.silica \
  trust/dangerous_bees_trust_edge.silica trust/dangerous_bees_trust_native.silica \
  config/bees_check.silica config/bees_check_trust.silica config/bees_trust_values.silica shim/bees_addr.silica
LNK_TEMPUS := trust/bees_pq_link.silica trust/bees_trust.atoms trust/bees_trust_frame.silica trust/dangerous_bees_pq_net.silica \
  trust/dangerous_bees_trust_edge.silica trust/dangerous_bees_trust_native.silica shim/bees_reporter.silica \
  tempus/bees_tempus.atoms tempus/bees_tempus_admit.silica tempus/bees_tempus_frame.silica tempus/bees_tempus_pq.silica \
  tempus/bees_tempus_store.silica tempus/bees_tempus_store_actor.silica tempus/bees_tempus_view.silica \
  tempus/dangerous_bees_tempus_conn.silica tempus/dangerous_bees_tempus_draws.silica \
  tempus_test/bees_tempus_test.atoms tempus_test/bees_tempus_test.silica
# a shell command: lib/ and its links to the units named
LINK_LIB = mkdir -p lib && for f in $(1); do ln -sfn "$(BEES_ROOT)/src/$$f" "lib/$$(basename $$f)" || exit 1; done
# PQC_encrypt's hosted package is one large unit, and its key store another: more than the 300 s a unit is given by default
SILICA_COMPILE_TIMEOUT := 5400
PQC_STDLIB_MODULES := dangerous_tcp_carrier.silica dangerous_sockets.silica wireframe.silica wire_etf.silica
# TRUST's own foreign functions (constant-time compare, the random source): native/trust
PQC_BEES_NATIVE := trust
