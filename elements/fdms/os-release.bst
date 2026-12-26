# freedesktop-dms: /usr/lib/os-release, /etc/os-release, /etc/issue and
# /etc/issue.net. Overrides gnome-build-meta.bst:gnomeos/os-release.bst so
# files/os-release/* stay unpatched upstream.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    case "%{branch}" in
      master) sdk_branch=Nightly ;;
      *) sdk_branch="%{branch}" ;;
    esac

    mkdir -p "%{install-root}%{indep-libdir}" "%{install-root}%{sysconfdir}"

    cat >"%{install-root}%{indep-libdir}/os-release" <<EOF
    NAME="freedesktop-dms"
    VERSION="${sdk_branch}"
    VERSION_ID="${sdk_branch}"
    ID="freedesktop-dms"
    ID_LIKE="org.freedesktop.platform"
    PRETTY_NAME="freedesktop-dms ${sdk_branch}"
    LOGO="freedesktop-dms"
    VARIANT="User (sysupdate)"
    VARIANT_ID="su-user"
    IMAGE_VERSION="%{image-version}"
    SYSEXT_LEVEL="%{image-version}"
    CONFEXT_LEVEL="%{image-version}"
    IMAGE_ID="user"
    DEFAULT_HOSTNAME="fdms-????-????"
    GNOMEOS_COMMIT="%{commit}"
    GNOMEOS_COMMIT_DATE="%{commit-date-pretty}"
    GNOMEOS_COMMITS_URL="https://github.com/jadams/freedesktop-dms/commits/%{commit}"
    EOF

    ln -sr "%{install-root}%{indep-libdir}/os-release" "%{install-root}%{sysconfdir}/os-release"

    cat >"%{install-root}%{sysconfdir}/issue" <<EOF
    freedesktop-dms ${sdk_branch} \n \l
    EOF

    cat >"%{install-root}%{sysconfdir}/issue.net" <<EOF
    freedesktop-dms ${sdk_branch} %h
    EOF
