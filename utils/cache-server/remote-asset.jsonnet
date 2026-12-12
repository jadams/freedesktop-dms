local common = import 'common.libsonnet';
{
  grpcServers: [common.publicServer(11002)],
  maximumMessageSizeBytes: common.maximumMessageSizeBytes,
  global: {},
  contentAddressableStorage: {
    chunkStorage: common.storage,
    chunkMappingStorage: { chunkMappingValidating: { backend: common.storage } },
    cdcParameterCache: { cacheSize: 1000, cacheDuration: '60s', cacheReplacementPolicy: 'LEAST_RECENTLY_USED' },
  },
  // Asset references live in bb-storage's action cache
  assetCache: { actionCache: common.storage },
  // Only stored assets are served; never download arbitrary URLs
  fetcher: { 'error': { code: 5, message: 'This cache does not fetch remote assets' } },
  allowUpdatesForInstances: [''],
  fetchAuthorizer: { allow: {} },
  pushAuthorizer: { allow: {} },
}
