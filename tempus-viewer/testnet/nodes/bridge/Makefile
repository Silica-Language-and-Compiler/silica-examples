# The testnet's bridge: a TRUST node (client only) and a TEMPUS node in one program, both over PQNoise (modelled on BEES's
# trials/c3_tempus_bridge/nodes/b1, design 17.2). Generated while the makefiles are read: lib/'s links, the MFA table of the
# functions edges may name (lib/bridge_fns.trust, from gen_nodes.py as stubs with the reply type), the per-type permission
# spec (edge.spec), the node unit, the TRUST root unit (trust_root.part) and from it the bridge's root unit
# dangerous_bridge.silica (the TEMPUS link part, the node part, the bridge part and the roles follow the TRUST text).
# The node's directory is also where it runs: PQC_encrypt keeps the bridge's TWO identities in one key store there.
# make BEES_ROOT=... SILICA_COMPILER=... build
LEAF_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
include $(LEAF_DIR)/../common.mk
DATA := $(TESTNET)/data
USES := --use bees_tempus_store --use bees_tempus_store_actor --use bees_tempus_node --use dangerous_bees_tempus_draws --use bees_tempus_bridge --use bees_tempus_test
GENERATED := dangerous_bridge
TRIAL_GENERATED_UNITS := $(GENERATED:=.silica)
ifeq ($(filter clean clean-generated,$(MAKECMDGOALS)),)
_ := $(shell cd "$(LEAF_DIR)" && { $(call LINK_LIB,$(LNK_TRUST) $(LNK_TEMPUS) tempus/bees_tempus_bridge.silica) && \
	python3 "$(DATA)/gen_nodes.py" --bridge --out . && \
	python3 "$(T)/bees_trust_gen.py" mfa -o lib lib/bridge_fns.trust && \
	python3 "$(T)/bees_tempus_gen.py" spec edge.spec lib/bees_tempus_spec.silica && \
	python3 "$(T)/bees_tempus_gen.py" unit "$(SRC_T)/bees_tempus_node.silica.in" lib/bees_tempus_node.silica && \
	python3 "$(T)/bees_trust_gen.py" edge dangerous_bridge trust_root.part /dev/null && \
	python3 "$(T)/bees_tempus_gen.py" bridge dangerous_bridge dangerous_bridge.silica trust_root.part $(USES) --part bees_tempus_node.part --part bees_tempus_bridge.part "$(ARGS_ROLE)" "$(KEYS_ROLE)" bridge.role; } 1>&2 || echo failed)
ifneq ($(_),)
$(error the generated units of the bridge could not be made)
endif
endif
PQC_ACTORS := session hasher signer
include $(BEES_ROOT)/tools/trial.mk
include $(BEES_ROOT)/tools/pqc_trial.mk
PAIRED := $(ENTRIES)
clean: clean-generated
.PHONY: clean-generated
clean-generated:
	@cd "$(LEAF_DIR)" && rm -rf lib dangerous_exposure_source && rm -f *.sams *.iface *.o $(GENERATED) $(GENERATED:=.silica) $(GENERATED:=.atoms) trust_root.part trust_root.atoms bridge.role edge.spec .exports.json silica.* __silica_runtime.* .pqc_links
