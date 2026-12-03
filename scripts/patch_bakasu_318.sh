#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KSU_DIR="${ROOT_DIR}/KernelSU/kernel"

if [ ! -d "${KSU_DIR}" ]; then
    echo "[-] KernelSU submodule not found at ${KSU_DIR}" >&2
    exit 1
fi

# Allow KSU_SUSFS on arm64 Linux 3.18 where thread_info lives on stack rather
# than inside task_struct (thread_info.flags is already 64-bit unsigned long).
sed -i 's/depends on THREAD_INFO_IN_TASK && 64BIT/depends on 64BIT/' "${KSU_DIR}/Kconfig"

# Allow building BakaSU + SUSFS on Linux 3.18.140 where backported static_key
# and VFS/SELinux SUSFS hooks are integrated in-tree.
sed -i 's/KERNEL_VERSION(4, 3, 0) && defined(CONFIG_KSU_SUSFS)/KERNEL_VERSION(3, 18, 0) \&\& defined(CONFIG_KSU_SUSFS)/' \
    "${KSU_DIR}/compat/kernel_compat.c"

echo "[+] BakaSU 3.18 compatibility patch applied cleanly"
