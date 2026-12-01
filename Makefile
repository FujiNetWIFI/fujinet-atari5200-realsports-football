# RealSports Football (Atari 5200) -- FujiNet two-player netplay.
#
#   make                 the netplay image (build/rsf_net.a52), SRV_HOST/SRV_PORT
#   make verify-org      split + rejoin of the original is byte-identical
#   make hook            local-only build + patch audit + mailbox rules
#   make run-hook        the local-only build in a MAME window: must play as stock
#   make run-lag         SOLO build, both seats 15 ticks late, in a window
#   make lag             the interception proof: START answered 15 ticks late
#   make det             determinism A/B: fuzz inputs; B adds stalls and per-tick
#                        jitter; every tick's whole-state checksum must match
#   make rig             2 x fujinet-pc + relay + 2 x MAME, fuzz inputs
#   make m4              desync injection -> detect -> push -> recover
#   make peerleft        the opponent walks out, both notice-screen branches
#   make play            two playable consoles side by side on this machine
#   make fullgame        a fuzzed short game (4x clock) to GAME OVER over the relay
#   make lobby           the relay's FujiNet Lobby registration, against a mock
#   make shots           README screenshots (docs/screenshots from build/rigshot)
#   make ladder          every gate, in order
#   make profile         M0: the stock game's RAM map (build/profile.txt)
#   make relay           the C relay (server/c)

SRV_HOST    ?= fujinet.online
SRV_PORT    ?= 9800
GAME_APPKEY ?= 42
RIG_PORT    ?= 9899
BUILD       := build
CA65        ?= ca65
LD65        ?= ld65
PY          ?= python3
ROM16       := $(BUILD)/rsf16.bin

SRCS := src/main.s src/boot.s src/hooks.s src/defs.inc src/vars.inc src/rsf.cfg \
        src/ui/text.s src/netcode/mailbox.s src/netcode/session.s \
        src/netcode/lockstep.s src/netcode/resync.s src/netcode/image.inc \
        tools/patches.py tools/build_rom.py tools/check_patch.py tools/checkrom.py

.PHONY: all verify-org hook run-hook run-lag det rig m4 peerleft play \
        profile relay clean FORCE fullgame shots lobby ladder lag
all: $(BUILD)/rsf_net.a52

$(BUILD):
	mkdir -p $@

# The original, found in rom/ by its SHA-1 (any file name).
$(ROM16): tools/romfile.py | $(BUILD)
	$(PY) tools/romfile.py $@

# The server endpoint is baked in; regenerate only when it changes.
$(BUILD)/srv_endpoint.inc: FORCE | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://%s:%s/", 0\n' "$(SRV_HOST)" "$(SRV_PORT)" > $@.tmp
	@cmp -s $@.tmp $@ || mv $@.tmp $@
	@rm -f $@.tmp
# Rig endpoints. Console 1's baked-in one is a dead port on purpose: its
# fujinet-pc carries the Lobby's server-URL appkey, so connecting at all
# proves that handoff. Console 2 runs on the build-time fallback.
$(BUILD)/rig_endpoint.inc: FORCE | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://127.0.0.1:%s/", 0\n' "$(RIG_PORT)" > $@.tmp
	@cmp -s $@.tmp $@ || mv $@.tmp $@
	@rm -f $@.tmp
$(BUILD)/rig_dead_endpoint.inc: | $(BUILD)
	@printf 'SRV_SPEC:       .byte "N:TCP://127.0.0.1:9/", 0\n' > $@
FORCE:

# build/<name>.a52 from the netcode assembled with that variant's flags
# $(call variant,name,flags,endpoint)
define variant
$(BUILD)/$(1).net: $(SRCS) $(2) $(BUILD)/srv_endpoint.inc $(BUILD)/rig_endpoint.inc $(BUILD)/rig_dead_endpoint.inc
	@mkdir -p $(BUILD)/$(1).d
	@cp $(3) $(BUILD)/$(1).d/srv_endpoint.inc
	$(CA65) -g -I src -I $(BUILD)/$(1).d -D GAME_APPKEY=$(GAME_APPKEY) $(4) -o $(BUILD)/$(1).o src/main.s
	$(LD65) -C src/rsf.cfg -o $$@ -Ln $(BUILD)/$(1).lbl -m $(BUILD)/$(1).map $(BUILD)/$(1).o
$(BUILD)/$(1).a52: $(BUILD)/$(1).net $(ROM16)
	PATCH_SKIP=$(5) $(PY) tools/build_rom.py $(ROM16) $$< $(BUILD)/$(1).lbl $$@
	$(PY) tools/check_patch.py $(ROM16) $$@
	$(PY) tools/checkrom.py $$@ $(BUILD)/$(1).map
endef

EP  := $(BUILD)/srv_endpoint.inc
REP := $(BUILD)/rig_endpoint.inc
DEP := $(BUILD)/rig_dead_endpoint.inc
$(eval $(call variant,rsf_net,,$(EP),-D BUILD_KIND=1))
$(eval $(call variant,rsf_hud,,$(EP),-D BUILD_KIND=1 -D HUD=1))
$(eval $(call variant,rsf_hook,,$(EP),-D BUILD_KIND=0))
$(eval $(call variant,rsf_lag,,$(EP),-D BUILD_KIND=2 -D SOLO_DELAY=15))
$(eval $(call variant,rsf_detA,,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1))
$(eval $(call variant,rsf_detB,,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D STALL_N=9 -D JITTER=1))
$(eval $(call variant,rsf_detN,,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D STALL_N=9 -D JITTER=1 -D NEG=1,65B9))
$(eval $(call variant,rsf_full,,$(EP),-D BUILD_KIND=2 -D FUZZ=1 -D TRACE=1 -D QUICKCLOCK=4))
$(eval $(call variant,rsf_full1,,$(DEP),-D BUILD_KIND=1 -D FUZZ=1 -D HUD=1 -D QUICKCLOCK=4 -D GUEST_SEED=17))
$(eval $(call variant,rsf_full2,,$(REP),-D BUILD_KIND=1 -D FUZZ=1 -D HUD=1 -D QUICKCLOCK=4 -D AUTO_JOIN=1 -D GUEST_SEED=34))
$(eval $(call variant,rsf_shot1,,$(DEP),-D BUILD_KIND=1 -D FUZZ=1 -D GUEST_SEED=17))
$(eval $(call variant,rsf_shot2,,$(REP),-D BUILD_KIND=1 -D FUZZ=1 -D AUTO_JOIN=1 -D GUEST_SEED=34))
$(eval $(call variant,rsf_rig1,,$(DEP),-D BUILD_KIND=1 -D FUZZ=1 -D HUD=1 -D GUEST_SEED=17))
$(eval $(call variant,rsf_rig2,,$(REP),-D BUILD_KIND=1 -D FUZZ=1 -D HUD=1 -D AUTO_JOIN=1 -D GUEST_SEED=34))
$(eval $(call variant,rsf_play,,$(REP),-D BUILD_KIND=1 -D HUD=1))

verify-org: $(ROM16)
	$(PY) tools/build_rom.py --org $(ROM16) $(BUILD)/org32.bin
	$(PY) tools/build_rom.py --split $(BUILD)/org32.bin $(BUILD)/org16.bin
	cmp $(ROM16) $(BUILD)/org16.bin && echo "verify-org: OK"

hook: $(BUILD)/rsf_hook.a52

run-hook: $(BUILD)/rsf_hook.a52
	emu/run.sh $<

run-lag: $(BUILD)/rsf_lag.a52
	emu/run.sh $<

lag: $(BUILD)/rsf_hook.a52 $(BUILD)/rsf_lag.a52
	test/run_lag.sh

# every gate, in order
ladder: verify-org hook lag det lobby rig m4 peerleft fullgame

det: $(BUILD)/rsf_detA.a52 $(BUILD)/rsf_detB.a52 $(BUILD)/rsf_detN.a52
	test/run_det.sh
	DET_B=detN DET_EXPECT=fail test/run_det.sh

relay:
	$(MAKE) -C server/c

rig: $(BUILD)/rsf_rig1.a52 $(BUILD)/rsf_rig2.a52 relay
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh

m4: $(BUILD)/rsf_rig1.a52 $(BUILD)/rsf_rig2.a52 relay
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=m4 test/run_rig.sh

peerleft: $(BUILD)/rsf_rig1.a52 $(BUILD)/rsf_rig2.a52 relay
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=peerleft LEAVE_MODE=clean test/run_rig.sh
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) RIG_MODE=peerleft LEAVE_MODE=timeout test/run_rig.sh

fullgame: $(BUILD)/rsf_full1.a52 $(BUILD)/rsf_full2.a52 relay
	RIG=$(BUILD)/rigfull IMG1=$(BUILD)/rsf_full1.a52 IMG2=$(BUILD)/rsf_full2.a52 RIG_SECS=840 \
	    RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh
	grep -q "GAME OVER" $(BUILD)/rigfull/c1.out && grep -q "GAME OVER" $(BUILD)/rigfull/c2.out \
	    && echo "fullgame: PASS -- both consoles reached GAME OVER in lockstep"

shots: $(BUILD)/rsf_shot1.a52 $(BUILD)/rsf_shot2.a52 relay
	RIG=$(BUILD)/rigshot IMG1=$(BUILD)/rsf_shot1.a52 IMG2=$(BUILD)/rsf_shot2.a52 RIG_MODE=peerleft \
	    LEAVE_MODE=clean RIG_SECS=240 LEAVE_SECS=170 SHOT_SES=1 SHOT_TICKS=600,1500,2200 \
	    RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) test/run_rig.sh

lobby: relay
	$(PY) tools/test_lobby_pub.py

play: $(BUILD)/rsf_play.a52 relay
	RIG_PORT=$(RIG_PORT) GAME_APPKEY=$(GAME_APPKEY) tools/play_local.sh

profile: $(ROM16)
	PROF_SECS=600 SECS=700 emu/run.sh $(ROM16) profile > $(BUILD)/profile.txt

clean:
	rm -rf $(BUILD)
