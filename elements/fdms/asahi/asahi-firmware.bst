# Aurora Silicon's vendor firmware extraction library and CLI (asahi-fwextract),
# used by asahi-fwupdate to refresh vendorfw/firmware.cpio on the ESP.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- freedesktop-sdk.bst:components/python3.bst

depends:
- freedesktop-sdk.bst:components/python3.bst
- fdms/asahi/lzfse.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    purelib="$(python3 -c 'import sysconfig; print(sysconfig.get_path("purelib"))')"
    install -d "%{install-root}${purelib}/asahi_firmware"
    cp -a asahi_firmware/. "%{install-root}${purelib}/asahi_firmware/"
    python3 -m compileall -q -f -d "${purelib}/asahi_firmware" "%{install-root}${purelib}/asahi_firmware"
    install -d "%{install-root}%{bindir}"
    cat > "%{install-root}%{bindir}/asahi-fwextract" <<'EOF'
    #!/usr/bin/python3
    import sys
    from asahi_firmware.update import main
    sys.exit(main())
    EOF
    chmod 0755 "%{install-root}%{bindir}/asahi-fwextract"

sources:
- kind: git_repo
  url: github:aurora-silicon/aurora-installer.git
  track: v*
  ref: v0.2.0-beta.3-0-g7602730695437cf159a442b72f8456c0c61cd0d0
