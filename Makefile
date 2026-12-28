DERIVED := build/DerivedData
APP     := $(DERIVED)/Build/Products/Debug/Jerox.app
XCODE   := xcodebuild -project Jerox.xcodeproj -scheme Jerox -configuration Debug -derivedDataPath $(DERIVED)

# Pure-Foundation logic, compiled on its own with its self-checks (no Xcode, no signing).
LOGIC := Jerox/Clipboard/Clip.swift Jerox/Clipboard/ClipboardHistory.swift \
         Jerox/Clipboard/PasteTransforms.swift Jerox/Clipboard/ClipClassifier.swift \
         Jerox/Rephrase/RephrasePrompts.swift Jerox/Rephrase/AIProviders.swift \
         Jerox/Rephrase/HuggingFace.swift Jerox/Rephrase/APIKey.swift \
         Jerox/Rephrase/JeroxProxy.swift \
         Jerox/Dictation/DictationText.swift Jerox/ScreenText/ScreenTextLayout.swift \
         Jerox/Notch/NotchLayout.swift Jerox/Notch/PeekQueue.swift Jerox/Notch/Wellness.swift Jerox/Notch/MacBanner.swift \
         Jerox/FaceID/FaceMatch.swift \
         Jerox/Notch/NotchCalculator.swift Jerox/Notch/ShellRunner.swift Packs/finance/MarketData.swift

.PHONY: build packs run test ci dmg clean

build:
	$(XCODE) build

run: build packs
	-pkill -x Jerox
	@# open fails with -600 while the old copy is still quitting
	@for i in $$(seq 50); do pgrep -x Jerox >/dev/null || break; sleep 0.1; done
	open $(APP) || { sleep 1; open $(APP); }

test:
	@mkdir -p build
	swiftc -D JEROX_CHECK -parse-as-library $(LOGIC) -o build/jerox-check
	build/jerox-check && echo "self-check passed"

ci: test
	$(XCODE) CODE_SIGNING_ALLOWED=NO build

# Versioned release: make dmg VERSION=1.2.3  (defaults to the latest v* tag). See docs/RELEASING.md.
dmg:
	scripts/release.sh $(VERSION)

clean:
	rm -rf build dist

# Downloadable features. Debug builds install them from build/packs.
packs:
	scripts/packs.sh
