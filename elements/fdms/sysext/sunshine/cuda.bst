# The parts of the CUDA toolkit that Sunshine's build needs (nvcc and the
# static CUDA runtime), from NVIDIA's per-component redistributable archives
# (redistrib_13.5.0.json). Build-only: Sunshine links cudart statically and
# loads libcuda from the NVIDIA driver at run time, so nothing here ends up
# in the image.
kind: manual

sources:
- kind: tar
  url: nvidia_cuda_redist:cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-13.5.37-archive.tar.xz
  ref: ac41262734f3c62cd75a502081cfae093b03b846d7f9274d8b1eb41f83209b96
  directory: cuda_nvcc
- kind: tar
  url: nvidia_cuda_redist:cuda_cudart/linux-x86_64/cuda_cudart-linux-x86_64-13.5.37-archive.tar.xz
  ref: 26ca1b8963ce1b73e0e77113c711730545cacaaee7233c0526477d96d4c621fe
  directory: cuda_cudart
- kind: tar
  url: nvidia_cuda_redist:cuda_crt/linux-x86_64/cuda_crt-linux-x86_64-13.5.37-archive.tar.xz
  ref: 0df5c0ca27392152f370751c82b27ff1ab67661e4810cfc7248e2e03479c9ae0
  directory: cuda_crt
- kind: tar
  url: nvidia_cuda_redist:libnvvm/linux-x86_64/libnvvm-linux-x86_64-13.5.37-archive.tar.xz
  ref: 8dd4866e387f0ce2259e8dcc91bebdbb59f84c6d4505b3bba46ae91b9a11dd16
  directory: libnvvm
- kind: tar
  url: nvidia_cuda_redist:cccl/linux-x86_64/cccl-linux-x86_64-13.3.5.0.6-archive.tar.xz
  ref: 5139f641e72df6b0c64ee9e68cabaeafa9a5e36a4b1f7d370a1dc0dac62dd72f
  directory: cccl

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

variables:
  cuda-prefix: '%{prefix}/lib/cuda'
  strip-binaries: ''

config:
  install-commands:
  - |
    # Merge the components into one toolkit tree, the layout nvcc and
    # CMake's FindCUDAToolkit expect
    mkdir -p "%{install-root}%{cuda-prefix}"
    for c in cuda_nvcc cuda_cudart cuda_crt libnvvm cccl; do
      cp -a "${c}"/. "%{install-root}%{cuda-prefix}/"
    done
    rm -f "%{install-root}%{cuda-prefix}/LICENSE"
    # nvcc.profile links from lib64; the archives use lib
    ln -s lib "%{install-root}%{cuda-prefix}/lib64"
    install -Dm0644 cuda_nvcc/LICENSE "%{install-root}%{datadir}/licenses/cuda/LICENSE"

public:
  bst:
    integration-commands: []
