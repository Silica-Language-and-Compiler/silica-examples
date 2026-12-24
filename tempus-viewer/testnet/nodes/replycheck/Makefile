# The reply check: one program (no network) that runs the content node's generated MFA entry for viewer:home/0 and prints the
# reply's bytes. Its lib/ is the content node's generated units (build nodes/content first), BEES's TRUST frame unit and the
# standard library's units they use.
LEAF_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
include $(LEAF_DIR)/../common.mk
include $(BEES_ROOT)/tools/silica.mk
CONTENT := $(TESTNET)/nodes/content/lib
LIBS := rep_content.silica rep_content.atoms rep_images.silica rep_images.atoms node_names.atoms bees_trust_mfa.silica bees_trust_mfa.atoms
STD := Carrier.silica wireframe.silica wire_etf.silica
# the links are made when this file is read, because trial.mk lists lib/*.atoms then
_ := $(shell mkdir -p "$(LEAF_DIR)/lib" && cd "$(LEAF_DIR)/lib" && for f in $(LIBS); do ln -sfn "$(CONTENT)/$$f" "$$f"; done && for f in $(STD); do ln -sfn "$(SILICA_STDLIB)/$$f" "$$f"; done && ln -sfn "$(BEES_ROOT)/src/trust/bees_trust.atoms" bees_trust.atoms && ln -sfn "$(BEES_ROOT)/src/trust/bees_trust_frame.silica" bees_trust_frame.silica)
include $(BEES_ROOT)/tools/trial.mk
.PHONY: clean-generated
clean-generated:
	@cd "$(LEAF_DIR)" && rm -rf lib && rm -f *.sams *.iface *.o replycheck silica.* __silica_runtime.*
