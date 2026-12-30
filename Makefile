config_dir ?= $(HOME)/.config/quickshell/kiroshi
patch_file := $(abspath quickshell/calculator.patch)

.PHONY: fix-popup-media
fix-popup-media:
	@if grep -Fq 'Ui.toggleSys(bar.screen)' "$(config_dir)/Bar.qml" && \
	    grep -Fq 'function toggleSys(origin)' "$(config_dir)/Ui.qml" && \
	    grep -Eq 'visible: anyOpen && panelOutput.ready|sourceComponent: (motion|card)\.shownPanel' "$(config_dir)/Panels.qml"; then exit 0; fi; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/popup-media-fix.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/popup-media-fix.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/popup-media-fix.patch; }

# Older patches match these exact labels. Keep custom names and all IPC,
# command, settings and session identifiers intact during upgrades.
.PHONY: update-display-names
install-desktop-widgets install-system install-audio install-lock-screen install-pywal install-launcher-screen: update-display-names
update-display-names:
	@set -e; cd "$(config_dir)"; \
	  for file in Theme.qml Launcher.qml PowerContent.qml Telemetry.qml Bar.qml KbLayout.qml Volume.qml ActiveOutput.qml scripts/wallpaper-set.sh; do \
	    if test -f "$$file" && grep -Ewq 'Kiroshi|KIROSHI' "$$file"; then \
	      sed -i --follow-symlinks -e 's/brand: "KIROSHI"/brand: "REVELATION"/' \
	        -e 's|▰▰ KIROSHI / |▰▰ REVELATION / |' \
	        -e 's/hint: "Kiroshi"/hint: "Revelation"/' \
	        -e 's/"-a", "Kiroshi Shell"/"-a", "Revelation Shell"/' \
	        -e 's/console\.warn("Kiroshi tray:/console.warn("Revelation tray:/' \
	        -e 's/console\.warn("Kiroshi:/console.warn("Revelation:/' \
	        -e 's/echo "Kiroshi:/echo "Revelation:/' "$$file"; \
	    fi; \
	  done

.PHONY: fix-mem-focus fix-notification-monitors fix-panel-layout fix-panel-visible fix-ui
fix-mem-focus:
	@grep -Eq 'sourceComponent: (motion|card)\.shownPanel' "$(config_dir)/Panels.qml" && exit 0; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/mem-no-focus.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/mem-no-focus.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/mem-no-focus.patch; }

fix-notification-monitors:
	@patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/notification-monitors.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/notification-monitors.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/notification-monitors.patch; }

fix-panel-layout:
	@grep -Eq 'sourceComponent: (motion|card)\.shownPanel' "$(config_dir)/Panels.qml" && exit 0; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/panels-height-fix.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/panels-height-fix.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/panels-height-fix.patch; }

fix-panel-visible:
	@grep -Eq 'sourceComponent: (motion|card)\.shownPanel' "$(config_dir)/Panels.qml" && exit 0; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/panels-visible-fix.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/panels-visible-fix.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/panels-visible-fix.patch; }

.PHONY: install-notification-style
install-notification-style:
	@if patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/notification-rules.patch >/dev/null 2>&1; then exit 0; fi; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/notification-style.patch >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/notification-style.patch && \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/notification-style.patch; }

install: install-notification-style
fix-ui: install-notification-style fix-popup-media fix-mem-focus fix-notification-monitors fix-panel-layout fix-panel-visible

.PHONY: update-shell
update-shell: fix-ui install-tags install-media install-app-mixer
install: install-media
.PHONY: install-media
install-media:
	@set -e; cd "$(config_dir)"; \
	  if ! grep -Fq 'Ui.mediaScreen === bar.modelData' Bar.qml && ! grep -Fq 'Sys.media.status =' Bar.qml; then \
	    patch --forward --batch -p1 < "$(CURDIR)/quickshell/media-bar-legacy.patch"; \
	  fi; \
	  for part in ui bar; do \
	    p="$(CURDIR)/quickshell/media-$$part.patch"; \
	    patch --dry-run --force -R -p1 < "$$p" >/dev/null 2>&1 || patch --dry-run --forward --batch -p1 < "$$p"; \
	  done; \
	  install -m644 "$(CURDIR)/quickshell/MediaPanel.qml" .; \
	  for part in ui bar; do \
	    p="$(CURDIR)/quickshell/media-$$part.patch"; \
	    patch --dry-run --force -R -p1 < "$$p" >/dev/null 2>&1 || patch --forward --batch -p1 < "$$p"; \
	  done; \
	  p="$(CURDIR)/quickshell/media-pause.patch"; \
	  patch --dry-run --force -R -p1 < "$$p" >/dev/null 2>&1 || patch --forward --batch -p1 < "$$p"; \
	  install -m644 "$(CURDIR)/quickshell/Media.qml" .

.PHONY: install install-calculator
install update-shell: install-launcher-search
.PHONY: install-launcher-search
install-launcher-search: install-calculator
	@p=quickshell/launcher-search.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
		patch --forward --batch -p1 -d "$(config_dir)" < "$$p"

install-calculator:
	cargo build --offline --release --bin kiroshi-calc
	@test -f "$(config_dir)/Launcher.qml"
	@if ! grep -Fq 'id: calculator' "$(config_dir)/Launcher.qml"; then \
		patch --forward --batch -p1 -d "$(config_dir)" < "$(patch_file)"; \
	fi
	@p=quickshell/calculator-expanded.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
		patch --forward --batch -p1 -d "$(config_dir)" < "$$p"
	install -m755 target/release/kiroshi-calc "$(config_dir)/kiroshi-calc"

.PHONY: install-launcher-screen install-wallpaper-bar
install: install-wallpaper-bar
install-launcher-screen:
	@install -m644 quickshell/ActiveOutput.qml "$(config_dir)/ActiveOutput.qml"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/launcher-fade.patch >/dev/null && \
	    ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/launcher-screen.patch >/dev/null; then \
		if patch --dry-run --force -p1 -d "$(config_dir)" < quickshell/launcher-screen-upgrade.patch >/dev/null; then \
			file=quickshell/launcher-screen-upgrade.patch; else file=quickshell/launcher-screen.patch; fi; \
		patch --dry-run --force -p1 -d "$(config_dir)" < "$$file" && patch --force -p1 -d "$(config_dir)" < "$$file"; \
	fi

install-wallpaper-bar: install-launcher-screen
	@set -e; for file in Ui Panels Bar Theme; do \
		patchfile="quickshell/$$file.qml.patch"; \
		if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$patchfile" >/dev/null; then \
			patch --dry-run --force -p1 -d "$(config_dir)" < "$$patchfile"; \
			patch --force -p1 -d "$(config_dir)" < "$$patchfile"; \
		fi; \
	done

.PHONY: install-system
install: install-system
install-system: install-telemetry
	cargo build --release --offline --bin kiroshi-layout
	install -m755 target/release/kiroshi-layout "$(config_dir)/"
	@p=quickshell/KbLayout.qml.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }

.PHONY: install-telemetry
update-shell: install-telemetry
telemetry_binary ?= target/release/kiroshi-telemetry
install-telemetry:
ifeq ($(telemetry_binary),target/release/kiroshi-telemetry)
	cargo build --release --offline --bin kiroshi-telemetry
endif
	@set -e; cd "$(config_dir)"; \
	  if ! grep -q 'property int telemetryPanelInterval:' Theme.qml; then \
	    grep -q 'readonly property int telemetryInterval:' Theme.qml; \
	    sed -i -E -e 's/^([[:space:]]*readonly property int telemetryInterval:) *2([[:space:]].*)?$$/\1 8/' \
	      -e '/readonly property int telemetryInterval:/a\    readonly property int telemetryPanelInterval: 1' Theme.qml; \
	  fi; \
	  if grep -q 'scripts/telemetry.sh' Telemetry.qml; then \
	    patch --forward --batch -p1 < "$(CURDIR)/quickshell/Telemetry.qml.patch"; \
	  fi
	install -m755 "$(telemetry_binary)" "$(config_dir)/"
	@if grep -Fq -e 'WidgetFeeds.sampling' -e 'property string sampleRequest:' "$(config_dir)/Telemetry.qml" && grep -Fq 'Theme.telemetryPanelInterval' "$(config_dir)/SysContent.qml"; then exit 0; fi; \
	  p=quickshell/adaptive-telemetry.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }

.PHONY: install-audio
install: install-audio
.PHONY: install-app-mixer
install-app-mixer:
	install -m644 quickshell/AppMixer.qml quickshell/AudioPanel.qml quickshell/PanelShade.qml "$(config_dir)/"

install-audio: install-wallpaper-bar install-app-mixer
	cargo build --offline --release --bin kiroshi-audio --bin kiroshi-bar
	@set -e; for file in Volume Ui shell; do \
		p=quickshell/audio-$$file.qml.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null || \
			patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	done
	install -m755 target/release/kiroshi-audio "$(config_dir)/"
	install -m644 quickshell/VolumeInput.qml "$(config_dir)/"
	@set -e; for file in Volume Ui shell; do \
		p=quickshell/audio-$$file.qml.patch; \
		if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null; then \
			patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
		fi; \
	done
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/audio-Bar.qml.patch >/dev/null; then \
		p=quickshell/audio-Bar.qml.patch; \
		if patch --dry-run --force -p1 -d "$(config_dir)" < quickshell/audio-input-upgrade.patch >/dev/null; then p=quickshell/audio-input-upgrade.patch; fi; \
		patch --dry-run --force -p1 -d "$(config_dir)" < "$$p" && patch --force -p1 -d "$(config_dir)" < "$$p"; \
	fi

mango_config ?= $(HOME)/.config/mango/config.conf
.PHONY: install-volume-controls
install-volume-controls: install-audio
	python3 quickshell/install-knob.py "$(mango_config)" "$(config_dir)/kiroshi-audio"

.PHONY: install-pywal
install: install-pywal
install-pywal:
	cargo build --offline --release --bin kiroshi-bar
	@command -v wal >/dev/null || { echo "Требуется pywal (команда wal)"; exit 1; }
	@set -e; for file in wallpaper-set.sh Theme.qml Wallpaper.qml WallpaperContent.qml; do \
		p=quickshell/wal-$$file.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null || \
			patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	done
	install -m644 quickshell/WalPalette.qml "$(config_dir)/"
	@set -e; for file in wallpaper-set.sh Theme.qml Wallpaper.qml WallpaperContent.qml; do \
		p=quickshell/wal-$$file.patch; \
		if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null; then \
			patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
		fi; \
	done

.PHONY: install-launcher-fade
install-launcher-fade: install-launcher-screen
	@test -f "$(mango_config)" && test -w "$(mango_config)"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/launcher-fade.patch >/dev/null; then \
		patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/launcher-fade.patch && \
		patch --forward --batch -p1 -d "$(config_dir)" < quickshell/launcher-fade.patch; \
	fi
	@rule='layer_rule=layer_name:kiroshi-launcher,animation_type_close:none'; \
		grep -Fxq "$$rule" "$(mango_config)" || printf '\n%s\n' "$$rule" >> "$(mango_config)"

.PHONY: install-tags
install: install-tags
install-tags:
	cargo build --offline --release --bin kiroshi-tags --bin kiroshi-bar
	@if ! grep -Fq 'MangoTagRow {' "$(config_dir)/Bar.qml"; then \
		patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags.patch && \
		patch --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags.patch; \
	fi
	install -m755 target/release/kiroshi-tags "$(config_dir)/"
	install -m644 quickshell/MangoTags.qml quickshell/MangoTagRow.qml "$(config_dir)/"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/mango-tags-inline.patch >/dev/null; then \
		patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags-inline.patch && \
		patch --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags-inline.patch; \
	fi

.PHONY: install-wallpaper-list
install: install-wallpaper-list
install-wallpaper-list: install-pywal
	cargo build --offline --release --bin kiroshi-wallpaper-list
	install -m755 target/release/kiroshi-wallpaper-list "$(config_dir)/"
	@set -e; for file in Wallpaper WallpaperContent; do \
		p=quickshell/list-$$file.qml.patch; \
		if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null; then \
			patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
			patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
		fi; \
	done
	$(MAKE) install-palettes

.PHONY: install-palettes install-wallpaper-effects migrate-wallpaper-palettes
install-desktop-widgets: install-wallpaper-effects
install-wallpaper-effects:
	install -m644 control/WidgetPrefs.qml control/WallpaperPreview.qml quickshell/WallpaperComboBox.qml quickshell/WallpaperFilter.qml quickshell/PalettePicker.qml "$(config_dir)/"
	install -Dm755 -t "$(config_dir)/scripts/" base/scripts/wallpaper-set.sh base/scripts/wallpaper-restore.sh quickshell/wallpaper-render.sh
	install -Dm644 -t "$(config_dir)/scripts/" base/scripts/wallpaper-ascii.py
	@if grep -Fq 'function setPalette(preset)' "$(config_dir)/Wallpaper.qml" && ! grep -Fq 'property Connections asciiChanges:' "$(config_dir)/Wallpaper.qml"; then \
	  patch --forward --batch -p2 -d "$(config_dir)" < quickshell/ascii-wallpaper.patch; fi
	@if grep -Fq 'function onAsciiWallpaperChanged()' "$(config_dir)/Wallpaper.qml"; then \
	  patch --forward --batch -p2 -d "$(config_dir)" < quickshell/ascii-wallpaper-options.patch; fi

update-shell: install-palettes
install-palettes:
	@command -v magick >/dev/null || { echo "Для фильтров требуется ImageMagick (magick)"; exit 1; }
	cargo build --offline --release --bin kiroshi-palette
	install -m755 target/release/kiroshi-palette "$(config_dir)/"
	install -Dm755 -t "$(config_dir)/scripts/" quickshell/apply-palette.sh base/scripts/swaybg-handoff.py base/scripts/mango-borders.py
	@if ! grep -Fq 'function setPalette(preset)' "$(config_dir)/Wallpaper.qml"; then $(MAKE) migrate-wallpaper-palettes; fi
	$(MAKE) install-wallpaper-effects

# These patches expect the original scripts, before installing the current renderer.
migrate-wallpaper-palettes:
	@patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/fixed-palettes.patch >/dev/null 2>&1 && exit 0; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/wallpaper-filter.patch >/dev/null 2>&1 && exit 0; \
	  p=quickshell/wallpaper-presets.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }
	@patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/fixed-palettes.patch >/dev/null 2>&1 && exit 0; \
	  p=quickshell/wallpaper-filter.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }
	@p=quickshell/fixed-palettes.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }

.PHONY: install-notification-rules
install update-shell: install-notification-rules
install-notification-rules: install-notification-style
	mkdir -p "$${XDG_STATE_HOME:-$(HOME)/.local/state}/kiroshi"
	install -m644 quickshell/NotificationRules.qml "$(config_dir)/"
	@p=quickshell/notification-rules.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }

lock_stage := $(CURDIR)/target/kiroshi-lock
.PHONY: stage-lock-screen preview-lock-screen install-lock-screen
stage-lock-screen:
	cargo build --release --offline --bin kiroshi-layout
	install -d "$(lock_stage)"
	install -m644 control/WidgetPrefs.qml quickshell/WalPalette.qml quickshell/WallpaperFrame.qml lock/*.js lock/*.qml "$(config_dir)/KbLayout.qml" "$(lock_stage)/"
	install -m755 lock/lock target/release/kiroshi-layout "$(lock_stage)/"

preview-lock-screen: stage-lock-screen
	qs -p "$(lock_stage)/Preview.qml"

install-lock-screen: stage-lock-screen
	@test -r /etc/pam.d/hyprlock
	install -d "$(config_dir)/kiroshi-lock"
	install -m644 "$(lock_stage)"/*.js "$(lock_stage)"/*.qml "$(config_dir)/kiroshi-lock/"
	install -m755 "$(lock_stage)/lock" "$(lock_stage)/kiroshi-layout" "$(config_dir)/kiroshi-lock/"
	@p=lock/power-lock.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }

.PHONY: install-default-lock
install-default-lock: install-lock-screen
	python3 lock/install-default.py "$(config_dir)/kiroshi-lock/lock" "$(mango_config)"

.PHONY: install-tray-close
tray_close_binary ?= target/release/kiroshi-tray-close
install-tray-close:
ifeq ($(tray_close_binary),target/release/kiroshi-tray-close)
	cargo build --release --offline --bin kiroshi-tray-close
endif
	install -m755 "$(tray_close_binary)" "$(config_dir)/kiroshi-tray-close"

.PHONY: install-network-services
install update-shell install-desktop-widgets: install-network-services
install-network-services:
	install -m644 base/Net.qml base/Bt.qml "$(config_dir)/"

.PHONY: install-desktop-widgets
install: install-desktop-widgets
clip_binary ?= target/release/kiroshi-clip-entry
.PHONY: install-clipboard
install-clipboard:
ifeq ($(clip_binary),target/release/kiroshi-clip-entry)
	cargo build --offline --release --bin kiroshi-clip-entry
endif
	install -m755 "$(clip_binary)" "$(config_dir)/kiroshi-clip-entry"
	@grep -Fq 'id: clipWatcher' "$(config_dir)/Launcher.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/clip-launcher.patch
	@grep -Fq '(?:clip|клип)' "$(config_dir)/Launcher.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/clip-command.patch

# Direct upgrades keep the modular bar. The staged Rust installer restores
# it later and applies the ASCII and panel patches after the newer layouts.
install-desktop-widgets: install-telemetry install-tray-close install-clipboard
	@sed -i '/^[[:space:]]*transform: PanelEntrance { openedPanel: root.requestedScreen; offset: -6 }$$/d' "$(config_dir)/Launcher.qml"
	@grep -Fq 'PanelEntrance {' "$(config_dir)/Panels.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/entrance-panels.patch
	@grep -Eq 'sourceComponent: (motion|card)\.shownPanel' "$(config_dir)/Panels.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/panel-close.patch
	@set -e; if grep -Fq 'id: modules' "$(config_dir)/Bar.qml" && ! grep -Fq 'sourceComponent: card.shownPanel' "$(config_dir)/Panels.qml"; then \
	  for name in ascii-interface panel-animations; do \
	    if test "$$name" = ascii-interface && grep -Fq 'AsciiOsd {}' "$(config_dir)/shell.qml"; then continue; fi; \
	    p="quickshell/$$name.patch"; \
	    patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p"; \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; \
	  done; fi
	install -m644 quickshell/PanelEntrance.qml quickshell/AppMixer.qml quickshell/AudioPanel.qml quickshell/MediaPanel.qml quickshell/WalPalette.qml "$(config_dir)/"
	install -m644 quickshell/Ascii*.qml control/AsciiArt.js control/AsciiCanvas.qml "$(config_dir)/"
	install -Dm644 -t "$(config_dir)/scripts/" base/scripts/ascii-boot.py base/scripts/ascii-weather.py base/scripts/layout-fix.py base/scripts/workspace.py base/scripts/display-rate.py base/scripts/terminal.zsh base/scripts/terminal-notify.py base/scripts/screen-tools.py base/scripts/keyboard-light.py base/scripts/tuf_lamp.py base/scripts/hi75.py base/scripts/keyboard_devices.py base/scripts/window-stats.py base/scripts/mango-borders.py
	install -m644 control/SettingsIndex.js quickshell/TimerUtils.js quickshell/QuickTimers.qml quickshell/TypingTools.qml quickshell/ScreenLighting.qml quickshell/RefreshPolicy.qml \
	    quickshell/CaptureModel.js quickshell/CaptureContent.qml quickshell/CaptureFeed.qml "$(config_dir)/"
	install -m644 quickshell/BarPointer.qml quickshell/DeviceHeat.qml quickshell/PowerTrial.qml "$(config_dir)/"
	install -m644 quickshell/MouseCharge.qml quickshell/MouseBatteryLabel.qml quickshell/PanelStack.qml quickshell/PanelCatalog.js quickshell/MachineMark.qml control/vxe.py "$(config_dir)/"
	install -m644 quickshell/Captions.qml quickshell/CaptionOverlay.qml control/captions.py "$(config_dir)/"
	install -m644 quickshell/BatteryGraph.qml quickshell/BorderController.qml quickshell/EdgeWave.qml \
	    quickshell/FrameCorner.qml quickshell/FrameMark.qml quickshell/IdlePause.qml quickshell/Lens.qml \
	    quickshell/MangoFeed.qml quickshell/LidSleep.qml quickshell/MangoTags.qml quickshell/MangoTagRow.qml quickshell/WindowRouter.qml quickshell/MonitorCard.qml quickshell/OverviewGrid.qml quickshell/PanelShade.qml \
	    quickshell/ScannerCard.qml quickshell/ScreenTool.qml quickshell/ScrollStrip.qml quickshell/ScreenshotEditor.qml quickshell/SessionHistory.qml quickshell/ToolBoard.qml \
	    quickshell/ToolWindows.qml quickshell/WallpaperFrame.qml quickshell/WallpaperField.qml quickshell/WallpaperRhythm.qml quickshell/WallpaperClock.qml \
	    quickshell/WindowOps.js quickshell/DevicePolicy.js quickshell/WindowProbe.qml "$(config_dir)/"
	install -m644 quickshell/NotificationRules.qml quickshell/TrayAction.qml quickshell/DesktopWidgets.qml quickshell/DesktopCard.qml quickshell/WidgetFeeds.qml quickshell/WidgetArt.js quickshell/widget-spectrum.conf "$(config_dir)/"
	@if ! grep -Fq -e 'delegate: DesktopWidgets {}' -e 'source: "DesktopWidgets.qml"' "$(config_dir)/shell.qml" || ! grep -q 'property var cpuHistory:' "$(config_dir)/Telemetry.qml"; then \
	  p=quickshell/desktop-widgets.patch; \
	  patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; fi
	@set -e; if ! grep -Fq -e 'WidgetFeeds.sampling' -e 'property string sampleRequest:' "$(config_dir)/Telemetry.qml"; then \
	  p=quickshell/widget-settings-telemetry.patch; \
	  patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	  patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; fi
	@set -e; if ! grep -Fq 'WidgetPrefs.accent ||' "$(config_dir)/Theme.qml"; then \
	  p=quickshell/widget-settings-theme.patch; \
	  patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	  patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; fi
	@grep -Fq 'WidgetPrefs.interval(' "$(config_dir)/Telemetry.qml" && exit 0; p=quickshell/power-cadence.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }
	@grep -Fq 'function checkBatteryAlert(' "$(config_dir)/Telemetry.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/battery-alerts.patch
	install -m644 quickshell/BatteryContent.qml "$(config_dir)/"
	@grep -Fq 'function toggleBattery(' "$(config_dir)/Ui.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/battery-panel.patch
	@if grep -Fq 'property real musicIntensity:' "$(config_dir)/Theme.qml"; then \
	  patch --forward --batch -p1 -d "$(config_dir)" < quickshell/static-theme.patch; \
	elif grep -Fq 'property color baseAccent:' "$(config_dir)/Theme.qml"; then \
	  sed -i -e 's/property color baseAccent:/property color accent:/' -e '/property color accent: WidgetPrefs.musicReactive/,/Behavior on accent/d' "$(config_dir)/Theme.qml"; fi
	@grep -Fq 'Theme.barHeight - 10' "$(config_dir)/Toasts.qml" && exit 0; p=quickshell/notification-offset.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }
	@grep -Fq 'id: trayContext' "$(config_dir)/Bar.qml" && exit 0; p=quickshell/tray-close.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }
	@set -e; for name in raise-toasts trim-history history-expiry; do \
	  if test "$$name" != raise-toasts && grep -Fq "readonly property Timer historyExpiry:" "$(config_dir)/Notif.qml"; then continue; fi; \
	  p=quickshell/$$name.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; done
	@grep -Fq 'readonly property Timer overflowTimer:' "$(config_dir)/Notif.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/history-overflow.patch
	@set -e; if ! grep -Fq 'id: closeProcessItem' "$(config_dir)/Bar.qml"; then \
	  if ! grep -Fq 'popupType: C.Popup.Window' "$(config_dir)/Bar.qml"; then \
	    patch --forward --batch -p1 -d "$(config_dir)" < quickshell/tray-popup.patch; fi; \
	  patch --forward --batch -p1 -d "$(config_dir)" < quickshell/tray-style.patch; fi

	@grep -Fq -e 'trayContext.visible = true' -e 'contextMenu.active = true' "$(config_dir)/Bar.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/tray-window.patch

	@grep -Fq 'id: muteItem' "$(config_dir)/Bar.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/tray-mute.patch
	@grep -Fq 'function openSender(n)' "$(config_dir)/Notif.qml" && grep -Fq 'Notif.openSender(toast.n)' "$(config_dir)/Toasts.qml" && exit 0; \
	  p=quickshell/notification-open-sender.patch; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  { patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p" && patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; }


	@if grep -Fq "component TrayAction:" "$(config_dir)/Bar.qml"; then patch --forward --batch -p1 -d "$(config_dir)" < quickshell/tray-action-file.patch; fi
	@grep -Fq 'pragma DefaultEnv QT_QUICK_BACKEND' "$(config_dir)/shell.qml" || sed -i '1i//@ pragma DefaultEnv QT_QUICK_BACKEND = software' "$(config_dir)/shell.qml"
ifeq ($(wall_list_binary),)
	cargo build --offline --release --bin kiroshi-wallpaper-list
endif
	install -m755 "$(if $(wall_list_binary),$(wall_list_binary),target/release/kiroshi-wallpaper-list)" "$(config_dir)/"
	@grep -Fq 'property var previews:' "$(config_dir)/Wallpaper.qml" || patch --batch --forward -p1 -d "$(config_dir)" < quickshell/cached-thumbnails.patch

	@grep -Fq 'function chooseWallpaper(' "$(config_dir)/WallpaperContent.qml" || patch --batch --forward -p1 -d "$(config_dir)" < quickshell/instant-selection.patch
	@grep -Fq -- '--cached-thumbnails' "$(config_dir)/Wallpaper.qml" || patch --batch --forward -p1 -d "$(config_dir)" < quickshell/visible-thumbnails.patch

	@if grep -Fq 'sourceComponent: card.shownPanel' "$(config_dir)/Panels.qml" && \
	      grep -Fq 'AsciiOsd {}' "$(config_dir)/shell.qml" && \
	      ! grep -Fq 'ToolWindows {}' "$(config_dir)/shell.qml"; then \
	  p=quickshell/desktop-tools.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'ToolWindows {}' "$(config_dir)/shell.qml" && ! grep -Fq 'QuickTimers.suggestions' "$(config_dir)/Launcher.qml"; then \
	  p=quickshell/session-tools.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'QuickTimers.suggestions' "$(config_dir)/Launcher.qml" && ! grep -Fq 'property string panelAction:' "$(config_dir)/Telemetry.qml"; then \
	  p=quickshell/workstation.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'property string panelAction:' "$(config_dir)/Telemetry.qml" && ! grep -Fq 'property string sampleRequest:' "$(config_dir)/Telemetry.qml"; then \
	  p=quickshell/efficiency.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'property string sampleRequest:' "$(config_dir)/Telemetry.qml" && ! grep -Fq 'id: pointerLayer' "$(config_dir)/Bar.qml"; then \
	  p=quickshell/system-center.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'id: pointerLayer' "$(config_dir)/Bar.qml" && ! grep -Fq 'WidgetPrefs.barSlots.mouseBattery' "$(config_dir)/Bar.qml"; then \
	  p=quickshell/control-lab.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'WidgetPrefs.barSlots.mouseBattery' "$(config_dir)/Bar.qml" && ! grep -Fq 'MouseBatteryLabel {' "$(config_dir)/Bar.qml"; then \
	  p=quickshell/mouse-icon.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'MouseBatteryLabel {' "$(config_dir)/Bar.qml" && ! grep -Fq 'signal toastShown(' "$(config_dir)/Notif.qml"; then \
	  p=quickshell/live-effects.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'signal toastShown(' "$(config_dir)/Notif.qml" && ! grep -Fq 'property string backlightDevice:' "$(config_dir)/Telemetry.qml"; then \
	  p=quickshell/lean-shell.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

	@if grep -Fq 'property string backlightDevice:' "$(config_dir)/Telemetry.qml" && ! grep -Fq 'property string selectedPreset:' "$(config_dir)/Wallpaper.qml"; then \
	  p=quickshell/wallpaper-selection.patch; \
	  patch --dry-run --forward --batch -p2 -d "$(config_dir)" < "$$p" && \
	    patch --forward --batch -p2 -d "$(config_dir)" < "$$p"; fi

.PHONY: control-bundle
control-bundle:
	python3 -B control/bundle.py

.PHONY: install-mango-logout
install-desktop-widgets: install-mango-logout
install-mango-logout:
	@grep -Fq '"mmsg", "dispatch", "quit"' "$(config_dir)/PowerContent.qml" || patch --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-logout.patch

.PHONY: install-black-bar-background
install update-shell install-desktop-widgets: install-black-bar-background
install-black-bar-background:
	@grep -Fq 'color: "#000000"' "$(config_dir)/Bar.qml" && exit 0; \
	  p="$(CURDIR)/quickshell/black-bar-background.patch"; \
	  patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null 2>&1 || \
	  patch --forward --batch -p1 -d "$(config_dir)" < "$$p"

.PHONY: install-power-minimal-action
install-desktop-widgets: install-power-minimal-action
install-power-minimal-action:
	@set -e; cd "$(config_dir)"; \
	  if grep -Fq 'id: minimalSwitch' PowerContent.qml; then patch --batch -R -p1 < "$(CURDIR)/quickshell/power-minimal-switch.patch"; fi; \
	  grep -Eq 'id: minimalAction|component QuickAction:' PowerContent.qml || patch --forward --batch -p1 < "$(CURDIR)/quickshell/power-minimal-action.patch"
