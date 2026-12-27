# The disk and the driver must be trustworthy before large downloads.
# shellcheck shell=bash
integrity_record=$STATE_DIR/integrity-passed

this_system() { echo "$(cat /sys/module/nvidia/version) $(uname -r)"; }
kernel_faults() { journalctl -k -b --no-pager 2>/dev/null | grep -E 'NVRM: Xid|intermapRegisterDmaMapping|dmaAllocMapping'; }
disk_errors() { btrfs device stats / | awk '$2 != 0 { bad = 1 } END { exit !bad }'; }

setup_baseline() {
  if grep -qxF "$(this_system)" "$integrity_record" 2>/dev/null; then
    ok "data integrity, tested with this driver and kernel"
    return
  fi
  say "  testing: 16 GB written, then read back 5 times, idle and again with the GPU busy"
  bash "$KIT/lib/integrity.sh" 16 || { fail "data integrity: do not download anything, see the README"; return 1; }
  this_system >"$integrity_record"
  changed "data integrity proven"
}
verify_baseline() {
  check "no disk errors" refused disk_errors
  check "no GPU faults in the kernel log since the start" refused kernel_faults
  check "integrity test passed with this driver and kernel" grep -qxF "$(this_system)" "$integrity_record"
}
