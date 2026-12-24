# The testnet's TEMPUS-only nodes: one sentinel and three edges, four programs from one leaf (modelled on BEES's
# trials/t3_tempus_nodes: the TEMPUS link part and the node part, one role file per node and one shared application,
# node.role), over PQNoise sessions (tempus/2). Each is a TEMPUS node and nothing else: no TRUST side. TEST network only.
# They are started EXTERNALLY DRIVEN with BEES's test unit (src/tempus_test), as the bridge is: see the README, Stage 3.
# Each program runs in a directory of its own, nodes/NAME, where PQC_encrypt keeps its identity (testnet/nodes/provision.py).
# Generated while the makefiles are read: lib/'s links, lib/bees_tempus_node.silica and the four root units.
# make BEES_ROOT=... SILICA_COMPILER=... build
LEAF_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
include $(LEAF_DIR)/../common.mk
ENTRY_ROLES := sentinel edge1 edge2 edge3
USES := --use bees_tempus_store --use bees_tempus_store_actor --use bees_tempus_node --use dangerous_bees_tempus_draws --use bees_tempus_test
GENERATED := $(ENTRY_ROLES:%=dangerous_%)
TRIAL_GENERATED_UNITS := $(GENERATED:=.silica)
ifeq ($(filter clean clean-generated,$(MAKECMDGOALS)),)
_ := $(shell cd "$(LEAF_DIR)" && { $(call LINK_LIB,$(LNK_TEMPUS)) && \
	python3 "$(T)/bees_tempus_gen.py" unit "$(SRC_T)/bees_tempus_node.silica.in" lib/bees_tempus_node.silica && \
	for n in $(ENTRY_ROLES); do python3 "$(T)/bees_tempus_gen.py" edge dangerous_$$n dangerous_$$n.silica $(USES) --part bees_tempus_node.part "$(ARGS_ROLE)" $$n.role node.role || exit 1; done; } 1>&2 || echo failed)
ifneq ($(_),)
$(error the generated units of the TEMPUS nodes could not be made)
endif
endif
# TEMPUS checks tokens, so PQC_encrypt's package has the signer too
PQC_ACTORS := session hasher signer
include $(BEES_ROOT)/tools/trial.mk
include $(BEES_ROOT)/tools/pqc_trial.mk
PAIRED := $(ENTRIES)
clean: clean-generated
.PHONY: clean-generated
clean-generated:
	@cd "$(LEAF_DIR)" && rm -rf lib dangerous_exposure_source && rm -f *.sams *.iface *.o $(GENERATED) $(GENERATED:=.silica) $(GENERATED:=.atoms) silica.* __silica_runtime.* .pqc_links
