// freedesktop-dms BuildStream cache: shared settings
{
  maximumMessageSizeBytes: 16 * 1024 * 1024,
  // Public listeners: TLS, and only clients with a certificate from our CA.
  publicServer(port): {
    listenAddresses: [':' + port],
    tls: {
      serverKeyPair: { files: {
        certificatePath: '/pki/server.crt',
        privateKeyPath: '/pki/server.key',
        refreshInterval: '3600s',
      } },
    },
    authenticationPolicy: {
      tlsClientCertificate: {
        clientCertificateAuthorities: importstr '/pki/ca.crt',
        validationJmespathExpression: { expression: '`true`' },
        metadataExtractionJmespathExpression: { expression: '`{}`' },
      },
    },
  },
  storage: {
    grpc: { client: { address: 'unix:///sock/storage.sock' } },
  },
  localStore(dir, blockBytes, mapBytes, newBlocks, chunking=false): {
    'local': {
      keyLocationMap: {
        onBlockDevice: { file: { path: '/storage/' + dir + '/key_location_map', sizeBytes: mapBytes } },
        maximumGetAttempts: 16,
        maximumPutAttempts: 64,
      },
      oldBlocks: 8,
      currentBlocks: 24,
      newBlocks: newBlocks,
      blocksOnBlockDevice: {
        source: { file: { path: '/storage/' + dir + '/blocks', sizeBytes: blockBytes } },
        spareBlocks: 3,
      },
      persistent: {
        stateDirectoryPath: '/storage/' + dir + '/persistent_state',
        minimumEpochInterval: '300s',
      },
    } + (if chunking then {
      // Content-defined chunking, as in Buildbarn's example deployment
      chunkingParameters: {
        minChunkSizeBytes: 256 * 1024,
        horizonSizeBytes: 8 * 256 * 1024,
      },
    } else {}),
  },
}
