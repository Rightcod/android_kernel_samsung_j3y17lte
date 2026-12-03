### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=Phantom Kernel + BakaSU + SUSFS v2.4.0 for Samsung Galaxy J3 2017 (SM-J330F / j3y17lte)
do.devicecheck=0
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=j3y17lte
device.name2=j3y17ltexx
device.name3=j3y17lteser
device.name4=j3y17ltedx
device.name5=SM-J330F
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
# boot shell variables (both upper and lower case for compatibility)
BLOCK=boot;
block=boot;
IS_SLOT_DEVICE=0;
is_slot_device=0;
RAMDISK_COMPRESSION=auto;
ramdisk_compression=auto;
PATCH_VBMETA_FLAG=auto;
patch_vbmeta_flag=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# boot install (kernel-only flash preserves existing ramdisk across OneUI and init_boot ROMs)
split_boot;
flash_boot;
## end boot install
