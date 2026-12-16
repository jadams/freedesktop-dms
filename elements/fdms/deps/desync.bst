# desync: casync-compatible chunking for delta downloads of the /usr image
# (fdms/delta.bst on the client, .github/scripts/publish-sysupdate.sh in CI).
kind: manual

sources:
- kind: git_repo
  url: github:folbricht/desync.git
  track: 'v*.*.*'
  ref: v1.2.1-0-g705e77eeec0f806f8bc3a41102dd53fd0f112a37
- kind: go_mod_vendor
  ref:
  - module: cel.dev/expr
    version: v0.25.3
    sha256sum: f70839b31938413671e1f9a01e675272fb4707741c569e31684a79143b808155
  - module: cloud.google.com/go
    version: v0.123.0
    sha256sum: e9c9509cf75beb9516795eeb113d01a20e2a71496a66ed736b6ed2a516878d52
  - module: cloud.google.com/go/auth
    version: v0.24.4
    sha256sum: d6be3b221d8c544b6913d726420b61382d3a41613c522586ecd204e1bea4fcfd
  - module: cloud.google.com/go/auth/oauth2adapt
    version: v0.3.1
    sha256sum: 8855fd4b18f5c557517363cb9ddfa9e7c2201428ffcb3056b36bffe4fbf3309c
  - module: cloud.google.com/go/compute/metadata
    version: v0.10.0
    sha256sum: 5814f9cc62d49d73e213091485cf977037ec4c219d1d831422c24f2f40735346
  - module: cloud.google.com/go/iam
    version: v1.15.1
    sha256sum: 4bc47493aeac6284680800927a5539655c7997c456cc62d58a555b37c57b7145
  - module: cloud.google.com/go/logging
    version: v1.20.0
    sha256sum: 54b05abef6e3e2d441d09d1e8490de3ded379d408334f14bcf940d43da6a3d6d
  - module: cloud.google.com/go/longrunning
    version: v1.5.0
    sha256sum: ce3d1bd4dc55e7fb9ea885fd774fb7945f63be1d24111ca15d54e261a96b82c5
  - module: cloud.google.com/go/monitoring
    version: v1.31.0
    sha256sum: 21d4f60533e6598b3f4d0c95e2969ac53e297c5de2af8a040645e0bed2ab0899
  - module: cloud.google.com/go/storage
    version: v1.71.1
    sha256sum: 061ad62cd88c8e6006ead25becd0cd4262861cdfd5ccdecee60ae52478751779
  - module: cloud.google.com/go/trace
    version: v1.17.0
    sha256sum: 2b274a4af7551d53be5f5714412adb4744b032a01038ca70fbaa288e30ed8028
  - module: github.com/GoogleCloudPlatform/opentelemetry-operations-go/exporter/metric
    version: v0.63.0
    sha256sum: 4d9a475cd857abf251a753e12461382a1349c0930daa500a79be19426317dc64
  - module: github.com/GoogleCloudPlatform/opentelemetry-operations-go/internal/cloudmock
    version: v0.63.0
    sha256sum: fcbc7aa12d1a69d13db9430d55a6f897200731ae37e56ff4f5200c213e08a3e0
  - module: github.com/GoogleCloudPlatform/opentelemetry-operations-go/internal/resourcemapping
    version: v0.63.0
    sha256sum: 2eef68789a5c52f6e6dfe6101421c2398dd75533c0133157ddcf513c184c4f0a
  - module: github.com/boljen/go-bitmap
    version: v0.0.0-20151001105940-23cd2fb0ce7d
    sha256sum: ee65d6ec255c8b36649f4fe49c35bd99ceffb4478a6f582fe7334ad47a9e9fbf
  - module: github.com/cespare/xxhash/v2
    version: v2.3.0
    sha256sum: 145a26cdc7c49db566017b807c4989ee7f7ddeb569423e9cb99f995fac3621d3
  - module: github.com/clipperhouse/uax29/v2
    version: v2.7.0
    sha256sum: 67b1278f1ffb4e4d783a390e48fe7396864650138e785d4b4bfca5914333f761
  - module: github.com/cncf/xds/go
    version: v0.0.0-20260202195803-dba9d589def2
    sha256sum: 6f1b8ceaaa6e773dba2595bfe7b75f54d98f901c8f1340d420138095b36778fa
  - module: github.com/cpuguy83/go-md2man/v2
    version: v2.0.6
    sha256sum: b8059316e38bcfd28b69d2c2b32d34b9e800ccaa1ff4b5a61022cbe98fa7c710
  - module: github.com/dchest/siphash
    version: v1.2.3
    sha256sum: 291faeb3d0f046d82357675347523408e456d2a53b11036163d08120f8127566
  - module: github.com/dustin/go-humanize
    version: v1.0.1
    sha256sum: 319404ea84c8a4e2d3d83f30988b006e7dd04976de3e1a1a90484ad94679fa46
  - module: github.com/envoyproxy/go-control-plane
    version: v0.14.0
    sha256sum: 79424a75c005ee0981601e44449347c62a3f35b3b2ea57af79a89c1f31d80906
  - module: github.com/envoyproxy/go-control-plane/envoy
    version: v1.40.0
    sha256sum: c44cff219bc2d0ea5def447667fa4b2c50519e0c6a0ae4550f29b3075f53e90e
  - module: github.com/envoyproxy/go-control-plane/ratelimit
    version: v0.1.0
    sha256sum: 1165c3cf1efb096a04a3d65b345f3780adce78f126583f7b98465c413a440766
  - module: github.com/envoyproxy/protoc-gen-validate
    version: v1.3.3
    sha256sum: 83a909ec95b94609da1f610a866e0553dd4ac3a7b485f7dc5c734692fa326754
  - module: github.com/fatih/color
    version: v1.19.0
    sha256sum: 694b4265dc678e2a65b196371d5a6ec4eed3739f12a16021dcd2f0c1355d0ec6
  - module: github.com/felixge/httpsnoop
    version: v1.1.0
    sha256sum: e3405a361843f8e69f64e41b523512925cd50fd5ea108b7912534922c31b00e7
  - module: github.com/folbricht/tempfile
    version: v0.0.1
    sha256sum: e14036d326c39268700a6b613ff35fa4a9db1791bbf4c542a91c37b7fc259b26
  - module: github.com/go-jose/go-jose/v4
    version: v4.1.6
    sha256sum: 62506f3369fc124682356bbe8eb442f982422401dda99ace200694efc962da76
  - module: github.com/go-logr/logr
    version: v1.4.4
    sha256sum: 3ab107c1d280ce798eaa744efd595982fa709d4023f3f38d24189827483c1710
  - module: github.com/go-logr/stdr
    version: v1.2.2
    sha256sum: 9dd6893bf700198485ae699640b49bc1efbc6c73b37cb5792a0476e1fd8f7fef
  - module: github.com/golang/protobuf
    version: v1.5.4
    sha256sum: 9a2f43d3eac8ceda506ebbeb4f229254b87235ce90346692a0e233614182190b
  - module: github.com/google/go-cmp
    version: v0.7.0
    sha256sum: 64a9ce046f2c320e3783fba0d1f4a15f8a18f0b009b67bf27f7630919db3f539
  - module: github.com/google/martian/v3
    version: v3.3.3
    sha256sum: 86fde455cfd8d04425d845d9a3c766069f3f1ab892c983be03ed9545c0889485
  - module: github.com/google/s2a-go
    version: v0.1.11
    sha256sum: ee48fb249912b3e655080ad30d938d6b8f9864e1d16242879a69f51519745f86
  - module: github.com/google/uuid
    version: v1.6.0
    sha256sum: d0f02f377217f42702e259684e06441edbf5140dddcc34ba9bea56038b38a6ed
  - module: github.com/googleapis/enterprise-certificate-proxy
    version: v0.3.25
    sha256sum: cce26ccf3612d6e094b807443618f628736df8aea0aa93db46c4abc34da7c470
  - module: github.com/googleapis/gax-go/v2
    version: v2.27.0
    sha256sum: aaa3967d42c6b5b6033eb004f5520352230ab6f71b9636545be284795538d0fc
  - module: github.com/hanwen/go-fuse/v2
    version: v2.11.0
    sha256sum: 0e68bc0c0c1a570d9c5f7d09a1fdc6fdc9c7030a85638565734bd971c8cf553b
  - module: github.com/inconshreveable/mousetrap
    version: v1.1.0
    sha256sum: 526674de624d7db108cfe7653ef110ccdfd97bc85026254224815567928ed243
  - module: github.com/klauspost/compress
    version: v1.20.5
    sha256sum: 2cb95c464f1c1522b3299759fe0dca47470451b0563274235f5910e5c8867847
  - module: github.com/klauspost/cpuid/v2
    version: v2.4.0
    sha256sum: 4e0c1281558514efccc2cc3ab78d430426486fe9101d6dcc9a1b090e05c26c69
  - module: github.com/klauspost/crc32
    version: v1.3.0
    sha256sum: 95e490929338e405a34537bc66dcb286d196055c4cb34cb526fbe5aef8d7a847
  - module: github.com/kr/fs
    version: v0.1.0
    sha256sum: d376bd98e81aea34585fc3b04bab76363e9e87cde69383964e57e9779f2af81e
  - module: github.com/kylelemons/godebug
    version: v1.1.0
    sha256sum: dbbd0ce8c2f4932bb03704d73026b21af12bd68d5b8f4798dbf10a487a2b6d13
  - module: github.com/mattn/go-colorable
    version: v0.1.15
    sha256sum: 221144f51cc5eeda0a72bd7b5832181b94240c1d760bde0b3428895e63e63339
  - module: github.com/mattn/go-isatty
    version: v0.0.22
    sha256sum: aee31e550fcdffd1fc4b8e7e7fa8bb59aa4311f9c0b51893f8c6837f8c3f7f37
  - module: github.com/mattn/go-runewidth
    version: v0.0.24
    sha256sum: d517d2a2c73f75892a25c895ed40313b4906264e76a64509e3c2215800d34210
  - module: github.com/minio/crc64nvme
    version: v1.1.1
    sha256sum: 276041e361bdd81dc28d03e3de9f7c80f784c616f0a7fa94fa34855fe2d0aa88
  - module: github.com/minio/md5-simd
    version: v1.1.2
    sha256sum: f829d35a6e6897db415af8888c4b074d1a253aee0e8fb7054b4d95477a81c3d6
  - module: github.com/minio/minio-go/v7
    version: v7.4.1
    sha256sum: ae4318fdb4a49fc4af0a43877d5f2a8a962731a79e7f63b37892d9921df007cb
  - module: github.com/moby/sys/mountinfo
    version: v0.7.2
    sha256sum: 94f79687bc3b72ca4cc60fafda851454fefc0ef04bdb4499e8c7c2b2e231b5d3
  - module: github.com/opencontainers/go-digest
    version: v1.0.0
    sha256sum: 615efb31ff6cd71035b8aa38c3659d8b4da46f3cd92ac807cb50449adfe37c86
  - module: github.com/opencontainers/image-spec
    version: v1.1.1
    sha256sum: 3a32eeb459719172947c20be78b5b7293c6ea84f4039184e846f6b676bc19574
  - module: github.com/philhofer/fwd
    version: v1.2.0
    sha256sum: de507513c5985cd0eebc0eccd6b4955da5e2a31814323775b886f29cf9971e98
  - module: github.com/pkg/sftp
    version: v1.13.13
    sha256sum: 83005cc2156ae435f0ba5b8a4125868467f6f0eab78c53e15b3ab5ee084c7fe5
  - module: github.com/pkg/xattr
    version: v0.4.12
    sha256sum: 3657614c6f28f6298164935f48af2515835ae04190ed9f6954b5cdf89b1aee21
  - module: github.com/planetscale/vtprotobuf
    version: v0.6.1-0.20240319094008-0393e58bdf10
    sha256sum: 6fdbac53c6ace58d732be8ec29c1aae928639eb12960cc4c52a9f7a25395ca05
  - module: github.com/rs/xid
    version: v1.6.0
    sha256sum: 395b1caa8a7e835e4721291e629dac4f6608db3918d6fe1eb2ed5e7561b62eb2
  - module: github.com/russross/blackfriday/v2
    version: v2.1.0
    sha256sum: 7852750d58a053ce38b01f2c203208817564f552ebf371b2b630081d7004c6ae
  - module: github.com/spf13/cobra
    version: v1.10.2
    sha256sum: a00aae6fcd631e0fde52c98604452ff70e1b73c3b8a560d68db15aff5e26872d
  - module: github.com/spf13/pflag
    version: v1.1.0
    sha256sum: 041f4b3813dc90681ef0d976b607a6f40a360acdd00e5dfe4111fd85f82bae46
  - module: github.com/spiffe/go-spiffe/v2
    version: v2.8.1
    sha256sum: df34d070c935ee4e5fa9f66ea5d82eaeb28f130be69b87805bf5a4ce6e2763ce
  - module: github.com/stretchr/testify
    version: v1.12.1
    sha256sum: 6874ed1c4b0b7e9feb27989b16c179b36590020633436ae260cefc5f5565589f
  - module: github.com/tinylib/msgp
    version: v1.6.4
    sha256sum: bd9770f34c96b48454a1721bb5c595305eb7f13ede94b53527882bf7bf157a39
  - module: github.com/zeebo/assert
    version: v1.3.0
    sha256sum: 1f01421d74ff37cb8247988155be9e6877d336029bcd887a1d035fd32d7ab6ae
  - module: github.com/zeebo/xxh3
    version: v1.1.0
    sha256sum: 0cd36657902317f81f3d31b217ebaca6f98dfb665f1af611d1db0904a689bcd1
  - module: go.opentelemetry.io/auto/sdk
    version: v1.2.1
    sha256sum: a08a16fc0a7041cdb875f47a260a56000632212c85f65a302a043c76380c8335
  - module: go.opentelemetry.io/contrib/detectors/gcp
    version: v1.47.0
    sha256sum: b40cf004d028fa22880b20770481bec897d6d390d383daef8576e077bbea6a0a
  - module: go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc
    version: v0.72.0
    sha256sum: 4a714fcf1be92ca6233ec6a719e2565f43ec6960fedbdb1195cb7cd112f1ca28
  - module: go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp
    version: v0.72.0
    sha256sum: e9e9f34bc563d5114bc6c2760cf2b3d15ae82b0bbd635cd534ae3ccce2ac3300
  - module: go.opentelemetry.io/otel
    version: v1.47.0
    sha256sum: 275ce19c11b3f26830a4b3d884e6a59f3e4ef51e519ef3fc3bcbcc5e71f9b37d
  - module: go.opentelemetry.io/otel/exporters/stdout/stdoutmetric
    version: v1.47.0
    sha256sum: 7ca6992d0343e6f8009101b72bf6bdf3b1a8664f8a271b4555e11fc009c69735
  - module: go.opentelemetry.io/otel/log
    version: v1.47.0
    sha256sum: 6f99ff1e779241c778d62872f651ea7bafce80246b5cfac321aa133f196ad811
  - module: go.opentelemetry.io/otel/metric
    version: v1.47.0
    sha256sum: cfa35ad1f540114d39a381cf8773ba7d2aab47f0fa42040d409e86dee9ab27f6
  - module: go.opentelemetry.io/otel/metric/x
    version: v0.69.0
    sha256sum: d2dc7a7fad22048cf68da510296251841e5f4e34dc97ffa5c502cd270fde541a
  - module: go.opentelemetry.io/otel/sdk
    version: v1.47.0
    sha256sum: c01b323e4173c1700ee0352533bdc26816d1e4fa33fb15a0c24b35f9978c4918
  - module: go.opentelemetry.io/otel/sdk/metric
    version: v1.47.0
    sha256sum: 0d63b5fa4f373296a54137ed76e74dfc0b267bb5e579f313d1e76eb1bd919c37
  - module: go.opentelemetry.io/otel/trace
    version: v1.47.0
    sha256sum: dfffa6cb848954b5d3413007b6553ad3e508a9fc992a81ab4bd9026c236229be
  - module: go.yaml.in/yaml/v3
    version: v3.0.5
    sha256sum: f2d70caa35f66283aec58b889af8c5f07c374c5934be27a738c1215263e19205
  - module: golang.org/x/crypto
    version: v0.60.0
    sha256sum: 9e6c799df7d9d95a47ca1773ba0d141ca6068059c9169bc79c18fe0e5b5e27a1
  - module: golang.org/x/net
    version: v0.63.0
    sha256sum: e155ed7fbcd5c8b799daca68c0a7bdf31eb793bda052eda207d1faf25863fffc
  - module: golang.org/x/oauth2
    version: v0.38.0
    sha256sum: d5a749d3b9bc1ccaaa21642643771f3164f2f56b0fa024b4fa2fce1ddfa28c90
  - module: golang.org/x/sync
    version: v0.25.0
    sha256sum: c27da17d7e217dec0c2f8c715e5ce2b92815fa76fc08da13c41a73dd6a67dfe0
  - module: golang.org/x/sys
    version: v0.50.0
    sha256sum: b115e8a144a7c9d1df3ffb8af20b283e162844b5b624a97ee342955cca69b9e6
  - module: golang.org/x/term
    version: v0.48.0
    sha256sum: 3f6dfe1b6031005d556ad54027c191636299aa4496fd631d1b1dcd23ada8bec7
  - module: golang.org/x/text
    version: v0.44.0
    sha256sum: e51c60a7d121a493048b1638023983ce183bd5d70df1db495423ce1415663202
  - module: golang.org/x/time
    version: v0.16.0
    sha256sum: ac27777be8088859ba3b1bea3648064dc95ff8bac3023b1b059d1ab126dc729e
  - module: gonum.org/v1/gonum
    version: v0.17.0
    sha256sum: dadeb3d260548de27375f7188bdfd5a175110120fd8ee8085a63b0dff2cae501
  - module: google.golang.org/api
    version: v0.317.0
    sha256sum: 6c2c881d494d4e6f26ae2bdfb63beb9fe735051ddabd008b0459c9ce479bfd97
  - module: google.golang.org/genproto
    version: v0.0.0-20261012220534-4341edf3f941
    sha256sum: f62a50ea7791768298f4e811acdbd05fe267a9b9ed1c7c4d57aa0f029c047db4
  - module: google.golang.org/genproto/googleapis/api
    version: v0.0.0-20261118221215-c8830f628b3f
    sha256sum: 2aa139319ba7673c79c92edfeefaec044f43863a6faf0ebba7ed8e01e9a806d4
  - module: google.golang.org/genproto/googleapis/rpc
    version: v0.0.0-20261118221215-c8830f628b3f
    sha256sum: 1b18694afce44cc916d447c506ece27d97ec9e92db8c2860a88fc0d1576ba794
  - module: google.golang.org/grpc
    version: v1.85.0
    sha256sum: bd1ce651075f55e5bad492f9e1ee7cc013f1b96770981556d2a9cb5ee2c31e1e
  - module: google.golang.org/protobuf
    version: v1.36.12
    sha256sum: 68f8a3174aff42950fd9bd02c11b45c6986eb8060508d124d1c3dd6bf86b9be6
  - module: gopkg.in/cheggaaa/pb.v1
    version: v1.0.28
    sha256sum: 39725f9f37aac44dd55bdc9ade65a2d066953a090456298d34203257fc7e8ee9
  - module: gopkg.in/ini.v1
    version: v1.68.0
    sha256sum: 8b22660a246b3154b204b1fa8e5a548bea558f972359478a66f9a2c0c4e92a4e
  - module: oras.land/oras-go/v2
    version: v2.7.0
    sha256sum: 2a56f2d2634df5312f4be664cabf0e3c425a8778a2b0cd5ae741b20f7672defb
build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:components/go.bst

runtime-depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

config:
  build-commands:
  # go_mod_vendor copies go.mod's go line into vendor/modules.txt with its
  # trailing comment (github.com/philhofer/fwd: "go 1.20 // ..."), which go
  # then misreads as the version "go"
  - sed -i 's|^\(## explicit; go [0-9.]*\) //.*|\1|' vendor/modules.txt
  - go build -trimpath -o desync ./cmd/desync
  install-commands:
  - install -Dm0755 desync -t "%{install-root}%{bindir}"
