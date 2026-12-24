# The recipe of one of the testnet's TRUST nodes (content, data, authority), included by the leaf's Makefile after it sets NODE.
# Modelled on BEES's trials/c3_tempus_bridge/nodes/t: a plain TRUST node over PQNoise. Generated while the makefiles are
# read: lib/rep_*.silica, lib/*.atoms, lib/node.trust and node.role from testnet/data/gen_nodes.py, the MFA table
# (bees_trust_gen.py mfa) and the root unit dangerous_NODE.silica (bees_trust_gen.py edge).
# The node's directory is also where it runs: PQC_encrypt keeps the node's identity in a key store there.
LEAF_DIR := $(abspath $(dir $(firstword $(MAKEFILE_LIST))))
include $(LEAF_DIR)/../common.mk
DATA := $(TESTNET)/data
GENERATED := dangerous_$(NODE)
TRIAL_GENERATED_UNITS := $(GENERATED:=.silica)
ifeq ($(filter clean clean-generated,$(MAKECMDGOALS)),)
_ := $(shell cd "$(LEAF_DIR)" && { $(call LINK_LIB,$(LNK_TRUST)) && \
	python3 "$(DATA)/gen_nodes.py" --node $(NODE) --out . && \
	python3 "$(T)/bees_trust_gen.py" mfa -o lib lib/node.trust && \
	python3 "$(T)/bees_trust_gen.py" edge dangerous_$(NODE) dangerous_$(NODE).silica "$(KEYS_ROLE)" node.role "$(TESTNET)/nodes/trust_node.role"; } 1>&2 || echo failed)
ifneq ($(_),)
$(error the generated units of $(NODE) could not be made)
endif
endif
include $(BEES_ROOT)/tools/trial.mk
include $(BEES_ROOT)/tools/pqc_trial.mk
PAIRED := $(ENTRIES)
clean: clean-generated
.PHONY: clean-generated
clean-generated:
	@cd "$(LEAF_DIR)" && rm -rf lib dangerous_exposure_source && rm -f *.sams *.iface *.o $(GENERATED) $(GENERATED:=.silica) $(GENERATED:=.atoms) node.role silica.* __silica_runtime.* .pqc_links
