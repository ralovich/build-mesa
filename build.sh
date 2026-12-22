#!/bin/bash

set -e # bail on failure
set -x # echo commands


# brew install coreutils glslang ninja meson libxshmfence libxrandr bison
PATH="/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/opt/bison/bin:$PATH"
export PATH

MESA_VERSION=26.2.7
MESA_SHA256=04294f75d22e9f61cd1e050206bc48b3d39366e788f1803a3368e3d5a872ce18
LLVM_VERSION=23.1.8
LLVM_SHA256=3c29e3e3f31b01df916fabbbf3590bb1901e6e88f96daa1891f9722a33916433

MESA_ARCH=arm64
TARGET_ARCH=arm64
LLVM_TARGETS_TO_BUILD=AArch64
TARGET_ARCH_NAME=aarch64

wget -c -nv https://archive.mesa3d.org/mesa-${MESA_VERSION}.tar.xz
echo "${MESA_SHA256} mesa-${MESA_VERSION}.tar.xz" | sha256sum -c
tar -xJf mesa-${MESA_VERSION}.tar.xz

wget -c -nv https://github.com/llvm/llvm-project/releases/download/llvmorg-${LLVM_VERSION}/llvm-project-${LLVM_VERSION}.src.tar.xz
echo "${LLVM_SHA256} llvm-project-${LLVM_VERSION}.src.tar.xz" | sha256sum -c
tar -xJf llvm-project-${LLVM_VERSION}.src.tar.xz

(
    rm -rf llvm.src cmake third-party libc
    mv llvm-project-${LLVM_VERSION}.src/llvm llvm.src
    mv llvm-project-${LLVM_VERSION}.src/cmake cmake
    mv llvm-project-${LLVM_VERSION}.src/third-party third-party
    mv llvm-project-${LLVM_VERSION}.src/libc libc
    cmake \
        -G Ninja \
        -S llvm.src \
        -B llvm.build-native \
        -D CMAKE_INSTALL_PREFIX="`pwd`/llvm-native" \
        -D CMAKE_BUILD_TYPE=Release \
        -D BUILD_SHARED_LIBS=OFF \
        -D LLVM_TARGETS_TO_BUILD=${LLVM_TARGETS_TO_BUILD} \
        -D LLVM_ENABLE_BACKTRACES=OFF \
        -D LLVM_ENABLE_UNWIND_TABLES=OFF \
        -D LLVM_ENABLE_CRASH_OVERRIDES=OFF \
        -D LLVM_ENABLE_LIBXML2=OFF \
        -D LLVM_ENABLE_LIBEDIT=OFF \
        -D LLVM_ENABLE_LIBPFM=OFF \
        -D LLVM_ENABLE_ZLIB=OFF \
        -D LLVM_ENABLE_Z3_SOLVER=OFF \
        -D LLVM_ENABLE_WARNINGS=OFF \
        -D LLVM_ENABLE_PEDANTIC=OFF \
        -D LLVM_ENABLE_WERROR=OFF \
        -D LLVM_ENABLE_ASSERTIONS=OFF \
        -D LLVM_BUILD_LLVM_DYLIB=ON \
        -D LLVM_ENABLE_RTTI=ON \
        -D LLVM_BUILD_LLVM_C_DYLIB=OFF \
        -D LLVM_BUILD_UTILS=OFF \
        -D LLVM_BUILD_TESTS=OFF \
        -D LLVM_BUILD_DOCS=OFF \
        -D LLVM_BUILD_EXAMPLES=OFF \
        -D LLVM_BUILD_BENCHMARKS=OFF \
        -D LLVM_INCLUDE_UTILS=OFF \
        -D LLVM_INCLUDE_TESTS=OFF \
        -D LLVM_INCLUDE_DOCS=OFF \
        -D LLVM_INCLUDE_EXAMPLES=OFF \
        -D LLVM_INCLUDE_BENCHMARKS=OFF \
        -D LLVM_ENABLE_BINDINGS=OFF \
        -D LLVM_OPTIMIZED_TABLEGEN=ON \
        -D LLVM_ENABLE_PLUGINS=OFF \
        -D LLVM_ENABLE_IDE=OFF
    ninja -C llvm.build-native llvm-tblgen llvm-config
    ninja -C llvm.build-native install-llvm-config
    ninja -C llvm.build-native llvm-headers llvm-libraries
    ninja -C llvm.build-native install-llvm-headers install-llvm-libraries
    #ninja -C llvm.build-${MESA_ARCH} llvm-headers llvm-libraries
    #ninja -C llvm.build-${MESA_ARCH} install-llvm-headers install-llvm-libraries
)

(
    python3 -m venv builder-venv
    source builder-venv/bin/activate && python3 -V
    pip install --upgrade pip
    pip install mako packaging setuptools pyyaml

    rm -rf mesa.src
    mv mesa-${MESA_VERSION} mesa.src
    mkdir -p mesa.src/subprojects/llvm && cp meson.llvm.build mesa.src/subprojects/llvm/meson.build
    sed -i '' 's/LLVM_VERSION/'"${LLVM_VERSION}"'/' mesa.src/subprojects/llvm/meson.build

    meson setup \
          mesa.build-${MESA_ARCH} \
          mesa.src \
          --prefix="`pwd`/mesa-lavapipe-${MESA_ARCH}" \
          --default-library=static \
          -Dbuildtype=release \
          -Db_ndebug=true \
          -Dllvm=enabled \
          -Dplatforms=macos \
          -Dglx=disabled \
          -Dgallium-drivers=llvmpipe \
          -Dvulkan-drivers=swrast \
          -Dopengl=false \
          -Dgles1=disabled \
          -Dgles2=disabled
    ninja -C mesa.build-${MESA_ARCH} install
    #python mesa.src/src/vulkan/util/vk_icd_gen.py --api-version 1.4 --xml mesa.src/src/vulkan/registry/vk.xml --lib-path vulkan_lvp.dylib --out mesa-lavapipe-${MESA_ARCH}/bin/lvp_icd.${TARGET_ARCH_NAME}.json
    # otool -L mesa-llvmpipe-${MESA_ARCH}/lib/libOSMesa*dylib
    ls -las1 mesa-lavapipe-${MESA_ARCH}/lib
    otool -L mesa-lavapipe-${MESA_ARCH}/lib/libvulkan_lvp.dylib


    meson setup \
          mesa.build-${MESA_ARCH} \
          mesa.src \
          --prefix="`pwd`/mesa-llvmpipe-${MESA_ARCH}" \
          --default-library=static \
          -Dbuildtype=release \
          -Db_ndebug=true \
          -Dllvm=enabled \
          -Dplatforms=macos,x11 \
          -Dglx=auto \
          -Dgallium-drivers=llvmpipe \
          -Dvulkan-drivers= \
          -Dopengl=true \
          -Dgles1=enabled \
          -Dgles2=enabled
    ninja -C mesa.build-${MESA_ARCH} install
    #python mesa.src/src/vulkan/util/vk_icd_gen.py --api-version 1.4 --xml mesa.src/src/vulkan/registry/vk.xml --lib-path vulkan_lvp.dylib --out mesa-llvmpipe-${MESA_ARCH}/bin/lvp_icd.${TARGET_ARCH_NAME}.json
    # otool -L mesa-llvmpipe-${MESA_ARCH}/lib/libOSMesa*dylib
    ls -las1R mesa-llvmpipe-${MESA_ARCH}/lib
    ls -las1R mesa-llvmpipe-${MESA_ARCH}/include
    #otool -L mesa-llvmpipe-${MESA_ARCH}/lib/libvulkan_lvp.dylib
)

if [ "${GITHUB_WORKFLOW}" != "" ]; then
    # (
    #     mkdir archive-osmesa
    #     cd archive-osmesa
    #     cp ../mesa-llvmpipe-${MESA_ARCH}/lib/libOSMesa*dylib .
    #     cp ../mesa-llvmpipe-${MESA_ARCH}/include/GL/osmesa.h .
    #     zip -r9v ../mesa-osmesa-${MESA_ARCH}-${MESA_VERSION}.zip *
    # )
    (
        mkdir archive-lavapipe
        cd archive-lavapipe
        cp ../mesa-lavapipe-${MESA_ARCH}/lib/libvulkan_lvp.dylib .
        cp ../mesa-lavapipe-${MESA_ARCH}/share/vulkan/icd.d/lvp_icd.aarch64.json .
        zip -r9v ../mesa-lavapipe-${MESA_ARCH}-${MESA_VERSION}.zip * 
    )
    (
        mkdir archive-llvmpipe
        cd archive-llvmpipe
        #cp ../mesa-llvmpipe-${MESA_ARCH}/lib/lib*GL*dylib .
        cp -r ../mesa-llvmpipe-${MESA_ARCH}/lib .
        cp -r ../mesa-llvmpipe-${MESA_ARCH}/include .
        #cp ../mesa-llvmpipe-${MESA_ARCH}/include/GL/osmesa.h .
        zip -r9v ../mesa-llvmpipe-${MESA_ARCH}-${MESA_VERSION}.zip *
    )

    echo LLVM_VERSION=${LLVM_VERSION}>>${GITHUB_OUTPUT}
    echo MESA_VERSION=${MESA_VERSION}>>${GITHUB_OUTPUT}
fi
