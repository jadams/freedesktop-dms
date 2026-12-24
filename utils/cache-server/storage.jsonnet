local common = import 'common.libsonnet';
// written by setup.sh (FDMS_CACHE_GIB)
local site = import 'site.libsonnet';
local GiB = 1024 * 1024 * 1024;
local MiB = 1024 * 1024;
{
  grpcServers: [
    common.publicServer(11001),
    // bb-remote-asset only: a socket in a directory only these containers'
    // UID can enter, so no other process on the host can write to the cache
    { listenPaths: ['/sock/storage.sock'], authenticationPolicy: { allow: {} } },
  ],
  maximumMessageSizeBytes: common.maximumMessageSizeBytes,
  global: {},
  supportedCompressors: ['ZSTD'],
  contentAddressableStorageServer: {
    contentAddressableStorage: {
      chunkStorage: common.localStore('cas-chunks', site.casGiB * GiB, 512 * MiB, 3, chunking=true),
      chunkMappingStorage: common.localStore('cas-chunk-mappings', 256 * MiB, 16 * MiB, 1),
    },
    getAuthorizer: { allow: {} },
    putAuthorizer: { allow: {} },
    findMissingAuthorizer: { allow: {} },
    maximumChunkCount: 100000,
  },
  actionCache: {
    backend: common.localStore('ac', 256 * MiB, 16 * MiB, 1),
    getAuthorizer: { allow: {} },
    putAuthorizer: { allow: {} },
  },
}
