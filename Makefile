RMAC      := tools/bin/rmac
RLN       := tools/bin/rln
PYTHON    := python3
BUILD_DIR := build
TARGET    := $(BUILD_DIR)/cyberviper.cof

RMACFLAGS := -fb -iinclude -isrc
RLNFLAGS  := -z -e -a 4000 x x

OBJS := \
	$(BUILD_DIR)/startup.o \
	$(BUILD_DIR)/input.o \
	$(BUILD_DIR)/game.o \
	$(BUILD_DIR)/hud.o \
	$(BUILD_DIR)/gpu_fx.o \
	$(BUILD_DIR)/dsp_audio.o \
	$(BUILD_DIR)/tables.o

.PHONY: all tools emu assets verify run clean

all: $(TARGET)

verify: $(TARGET)
	$(PYTHON) scripts/verify_rom.py

tools:
	./scripts/setup_tools.sh

emu:
	./scripts/setup_bigpemu.sh

assets: src/gen_tables.inc src/gen_voices.inc src/gen_face.inc

src/gen_tables.inc: scripts/gen_assets.py
	$(PYTHON) scripts/gen_assets.py $@

src/gen_face.inc: scripts/gen_face.py
	$(PYTHON) scripts/gen_face.py $@

src/gen_voices.inc: scripts/gen_voices.py
	$(PYTHON) scripts/gen_voices.py process

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/%.o: src/%.s include/jaguar.inc include/shared.inc src/gen_tables.inc src/gen_voices.inc src/gen_face.inc | $(BUILD_DIR)
	$(RMAC) $(RMACFLAGS) -o $@ $<

$(TARGET): $(OBJS)
	$(RLN) $(RLNFLAGS) -o $@ $(OBJS)
	@echo "==> Built $(TARGET)"
	@ls -lh $(TARGET)

run: all
	./scripts/run_emu.sh $(TARGET)

clean:
	rm -rf $(BUILD_DIR) src/gen_tables.inc src/gen_face.inc
