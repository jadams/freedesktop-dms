# The parts of the CUDA toolkit that Sunshine's build needs (nvcc and the
# static CUDA runtime), from NVIDIA's per-component redistributable archives
# (redistrib_13.5.1.json). Build-only: Sunshine links cudart statically and
# loads libcuda from the NVIDIA driver at run time, so nothing here ends up
# in the image.
kind: manual

sources:
- kind: tar
  url: nvidia_cuda_redist:cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-13.5.79-archive.tar.xz
  ref: 76d11137cd996c32fbc81e6100625767101d6134a7f0a8d53ed6cbe8cb92b98d
  directory: cuda_nvcc
- kind: tar
  url: nvidia_cuda_redist:cuda_cudart/linux-x86_64/cuda_cudart-linux-x86_64-13.5.76-archive.tar.xz
  ref: f1d6e5fa74d91c7c18ebeeb13d0067530ad288b6b173b643167a97b8870a3826
  directory: cuda_cudart
- kind: tar
  url: nvidia_cuda_redist:cuda_crt/linux-x86_64/cuda_crt-linux-x86_64-13.5.79-archive.tar.xz
  ref: 4112b29757a19e88b2a3e580575f067b16e2699d331b4323967ee1951bc7be5c
  directory: cuda_crt
- kind: tar
  url: nvidia_cuda_redist:libnvvm/linux-x86_64/libnvvm-linux-x86_64-13.5.79-archive.tar.xz
  ref: 00f710d7596767458b8fb40ed184d7649ec6861e88666cd96288b5daa46ec130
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
