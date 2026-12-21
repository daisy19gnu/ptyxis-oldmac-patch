# gatehelper.app と検査用の fixtures/*.app を作る (10.11 の Mac で make)
CC = clang
CFLAGS = -Wall -O1
FIX = fixtures/nowindow.app fixtures/quick-exit.app fixtures/blank-window.app fixtures/text-window.app

all: gatehelper.app $(FIX)

# $(call bundle,<.app>,<実行ファイル名>)
define bundle
	mkdir -p $(1)/Contents/MacOS
	printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>%s</string><key>CFBundleIdentifier</key><string>local.oldmac.%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' $(2) $(2) > $(1)/Contents/Info.plist
endef

gatehelper.app: gatehelper.c
	$(call bundle,$@,gatehelper)
	$(CC) $(CFLAGS) -o $@/Contents/MacOS/gatehelper $< -framework ApplicationServices -framework ImageIO

fixtures/nowindow.app: fixtures/nowindow.c
	$(call bundle,$@,fx-nowindow)
	$(CC) $(CFLAGS) -o $@/Contents/MacOS/fx-nowindow $<
fixtures/quick-exit.app: fixtures/quick-exit.c
	$(call bundle,$@,fx-quick-exit)
	$(CC) $(CFLAGS) -o $@/Contents/MacOS/fx-quick-exit $<
fixtures/blank-window.app: fixtures/window.c
	$(call bundle,$@,fx-blank-window)
	$(CC) $(CFLAGS) -o $@/Contents/MacOS/fx-blank-window $< -framework Cocoa
fixtures/text-window.app: fixtures/window.c
	$(call bundle,$@,fx-text-window)
	$(CC) $(CFLAGS) -DWITH_TEXT -o $@/Contents/MacOS/fx-text-window $< -framework Cocoa

clean:
	rm -rf gatehelper.app $(FIX) ../out
.PHONY: all clean
