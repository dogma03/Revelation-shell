config_dir ?= $(HOME)/.config/quickshell/kiroshi
patch_file := $(abspath quickshell/calculator.patch)

.PHONY: install
install:
	cargo build --offline --release
	@test -f "$(config_dir)/Launcher.qml"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$(patch_file)" >/dev/null; then \
		patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$(patch_file)" || exit 1; \
	fi
	install -m755 target/release/kiroshi-calc "$(config_dir)/kiroshi-calc"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$(patch_file)" >/dev/null; then \
		patch --forward --batch -p1 -d "$(config_dir)" < "$(patch_file)"; \
	fi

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
install-system:
	cargo build --release --offline --bin kiroshi-layout --bin kiroshi-telemetry
	@set -e; for file in KbLayout Telemetry; do \
		p=quickshell/$$file.qml.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null || \
			patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	done
	install -m755 target/release/kiroshi-layout target/release/kiroshi-telemetry "$(config_dir)/"
	@set -e; for file in KbLayout Telemetry; do \
		p=quickshell/$$file.qml.patch; \
		if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null; then \
			patch --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
		fi; \
	done

.PHONY: install-audio
install: install-audio
install-audio: install-wallpaper-bar
	cargo build --offline --release --bin kiroshi-audio --bin kiroshi-bar
	@set -e; for file in Volume Ui shell; do \
		p=quickshell/audio-$$file.qml.patch; \
		patch --dry-run --force -R -p1 -d "$(config_dir)" < "$$p" >/dev/null || \
			patch --dry-run --forward --batch -p1 -d "$(config_dir)" < "$$p"; \
	done
	install -m755 target/release/kiroshi-audio "$(config_dir)/"
	install -m644 quickshell/AudioPanel.qml quickshell/VolumeInput.qml "$(config_dir)/"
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
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/mango-tags.patch >/dev/null; then \
		patch --dry-run --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags.patch; \
	fi
	install -m755 target/release/kiroshi-tags "$(config_dir)/"
	install -m644 quickshell/MangoTags.qml quickshell/MangoTagRow.qml "$(config_dir)/"
	@if ! patch --dry-run --force -R -p1 -d "$(config_dir)" < quickshell/mango-tags.patch >/dev/null; then \
		patch --forward --batch -p1 -d "$(config_dir)" < quickshell/mango-tags.patch; \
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
