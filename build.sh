#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${OUT_DIR:-${ROOT_DIR}/out}"
BUILD_OUT="${BUILD_OUT:-${ROOT_DIR}/build_out}"
CLEAN_BUILD="${CLEAN_BUILD:-0}"

export ARCH=arm64
export SUBARCH=arm64
export ANDROID_MAJOR_VERSION=q
export PLATFORM_VERSION=10.0.0
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-Phantom}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-J330F-CI}"
export TERM="${TERM:-xterm}"

resolve_toolchain() {
    if [ -n "${CROSS_COMPILE:-}" ] && command -v "${CROSS_COMPILE}gcc" >/dev/null 2>&1; then
        return 0
    fi

    local candidates=()
    if [ -n "${TOOLCHAIN_DIR:-}" ]; then
        candidates+=("${TOOLCHAIN_DIR}")
    fi
    candidates+=(
        "${ROOT_DIR}/.toolchain/aarch64-linux-android-4.9"
        "${HOME}/lineage-23.2/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9"
    )

    local dir
    for dir in "${candidates[@]}"; do
        if [ -x "${dir}/bin/aarch64-linux-android-gcc" ]; then
            export PATH="${dir}/bin:${PATH}"
            export CROSS_COMPILE="${dir}/bin/aarch64-linux-android-"
            return 0
        fi
    done

    local tc_dest="${ROOT_DIR}/.toolchain/aarch64-linux-android-4.9"
    echo "[*] Cloning GCC 4.9 AArch64 toolchain into ${tc_dest}..."
    mkdir -p "$(dirname "${tc_dest}")"
    git clone --depth=1 -b lineage-19.1 \
        https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9.git \
        "${tc_dest}"
    export PATH="${tc_dest}/bin:${PATH}"
    export CROSS_COMPILE="${tc_dest}/bin/aarch64-linux-android-"
}

resolve_toolchain
echo "[+] Using CROSS_COMPILE=${CROSS_COMPILE}"

if [ ! -f "${ROOT_DIR}/KernelSU/kernel/Kconfig" ]; then
    echo "[*] Initializing BakaSU submodule..."
    git -C "${ROOT_DIR}" submodule update --init --recursive
fi

"${ROOT_DIR}/scripts/patch_bakasu_318.sh"

if [ "${CLEAN_BUILD}" = "1" ]; then
    rm -rf "${OUT_DIR}" "${BUILD_OUT}"
fi
mkdir -p "${OUT_DIR}" "${BUILD_OUT}"

echo "[*] Generating defconfig (j3y17lte + aosp + phantom + ksu)..."
DEFCONFIG_FRAGS=(
    "${ROOT_DIR}/arch/arm64/configs/exynos7570-j3y17lte_defconfig"
    "${ROOT_DIR}/arch/arm64/configs/exynos7570-aosp_defconfig"
    "${ROOT_DIR}/arch/arm64/configs/exynos7570-phantom_defconfig"
    "${ROOT_DIR}/arch/arm64/configs/exynos7570-ksu_defconfig"
)
if [ "${HIDE_CGROUPS:-0}" = "1" ]; then
    DEFCONFIG_FRAGS+=("${ROOT_DIR}/arch/arm64/configs/exynos7570-a17-recovery.config")
fi
KCONFIG_CONFIG="${OUT_DIR}/.config" "${ROOT_DIR}/scripts/kconfig/merge_config.sh" \
    -m -O "${OUT_DIR}" \
    "${DEFCONFIG_FRAGS[@]}"

make -C "${ROOT_DIR}" O="${OUT_DIR}" ARCH=arm64 CROSS_COMPILE="${CROSS_COMPILE}" olddefconfig

JOBS="${JOBS:-$(nproc)}"
echo "[*] Building kernel Image + DTBs with ${JOBS} jobs..."
make -C "${ROOT_DIR}" O="${OUT_DIR}" ARCH=arm64 CROSS_COMPILE="${CROSS_COMPILE}" -j"${JOBS}" Image dtbs

KERNEL_IMG="${OUT_DIR}/arch/arm64/boot/Image"
if [ ! -f "${KERNEL_IMG}" ]; then
    echo "[-] Kernel Image not generated at ${KERNEL_IMG}" >&2
    exit 1
fi
cp -f "${KERNEL_IMG}" "${BUILD_OUT}/Image"

echo "[*] Building dtbtool and generating dt.img..."
DTBTOOL_BIN="${OUT_DIR}/dtbtool"
if command -v gcc >/dev/null 2>&1; then
    gcc -O2 -I"${ROOT_DIR}/scripts/dtc/libfdt" \
        "${ROOT_DIR}/scripts/dtbtool_exynos/dtbtool.c" \
        "${ROOT_DIR}/scripts/dtc/libfdt/fdt.c" \
        "${ROOT_DIR}/scripts/dtc/libfdt/fdt_ro.c" \
        -o "${DTBTOOL_BIN}"
else
    DTBTOOL_BIN="${ROOT_DIR}/scripts/dtbtool_exynos/dtbTool"
fi

DTB_STAGE="${OUT_DIR}/dtb_j3"
rm -rf "${DTB_STAGE}"
mkdir -p "${DTB_STAGE}"
cp -f "${OUT_DIR}"/arch/arm64/boot/dts/exynos7570-j3y17lte_eur_open_*.dtb "${DTB_STAGE}/"
"${DTBTOOL_BIN}" -o "${BUILD_OUT}/dt.img" -d "${DTB_STAGE}/" -s 2048

echo "[*] Repacking standalone boot.img via A.I.K..."
AIK_WORK="${OUT_DIR}/aik_work"
rm -rf "${AIK_WORK}"
mkdir -p "${AIK_WORK}"
cp -a "${ROOT_DIR}/PHANTOM/A.I.K/." "${AIK_WORK}/"
cp -a "${ROOT_DIR}/PHANTOM/universal7570/." "${AIK_WORK}/"
cp -f "${BUILD_OUT}/Image" "${AIK_WORK}/split_img/boot.img-zImage"
cp -f "${BUILD_OUT}/dt.img" "${AIK_WORK}/split_img/boot.img-dtb"
(
    cd "${AIK_WORK}"
    ./repackimg.sh >/dev/null
)
cp -f "${AIK_WORK}/image-new.img" "${BUILD_OUT}/boot.img"
if [ "$(tail -c 16 "${BUILD_OUT}/boot.img" 2>/dev/null | tr -d '\0' || true)" != "SEANDROIDENFORCE" ]; then
    printf 'SEANDROIDENFORCE' >> "${BUILD_OUT}/boot.img"
fi

SHORT_SHA="$(git -C "${ROOT_DIR}" rev-parse --short HEAD 2>/dev/null || echo 'local')"
ZIP_NAME="AnyKernel3-J330F-Phantom-${SHORT_SHA}.zip"
AK3_WORK="${OUT_DIR}/ak3_work"
echo "[*] Creating AnyKernel3 package (${ZIP_NAME})..."
rm -rf "${AK3_WORK}" "${BUILD_OUT}"/AnyKernel3-*.zip
cp -a "${ROOT_DIR}/anykernel" "${AK3_WORK}"
cp -f "${BUILD_OUT}/Image" "${AK3_WORK}/Image"
cp -f "${BUILD_OUT}/dt.img" "${AK3_WORK}/dt.img"
(
    cd "${AK3_WORK}"
    zip -r9 "${BUILD_OUT}/${ZIP_NAME}" . -x '*.git*' >/dev/null
)

(
    cd "${BUILD_OUT}"
    sha256sum Image dt.img boot.img "${ZIP_NAME}" > SHA256SUM.txt
)

echo "[+] Build finished cleanly:"
ls -lh "${BUILD_OUT}"
cat "${BUILD_OUT}/SHA256SUM.txt"
