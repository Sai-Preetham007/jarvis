APP        := build/Jarvis.app
BUNDLE_ID  := com.jarvis.dictation
CERT_NAME  := Jarvis Local Signing
# Use the stable local certificate if it exists (keeps macOS permissions across
# rebuilds); otherwise fall back to ad-hoc signing.
SIGN_ID    := $(shell security find-certificate -c "$(CERT_NAME)" >/dev/null 2>&1 && echo "$(CERT_NAME)" || echo "-")

.PHONY: build app test run install uninstall cert clean

build: app

app:
	swift build -c release --product Jarvis
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp .build/release/Jarvis $(APP)/Contents/MacOS/Jarvis
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	codesign --force --sign "$(SIGN_ID)" --identifier $(BUNDLE_ID) $(APP)
	@echo "Built $(APP) (signed with: $(SIGN_ID))"

test:
	swift run JarvisCoreChecks

run: app
	-pkill -x Jarvis
	open $(APP)

install: app
	-pkill -x Jarvis
	rm -rf /Applications/Jarvis.app
	cp -R $(APP) /Applications/Jarvis.app
	open /Applications/Jarvis.app
	@echo "Installed to /Applications/Jarvis.app"

uninstall:
	-pkill -x Jarvis
	rm -rf /Applications/Jarvis.app
	tccutil reset All $(BUNDLE_ID) || true

cert:
	./scripts/make-cert.sh "$(CERT_NAME)"

clean:
	rm -rf .build build
