# Sourced by vm and vmssh after they set $vm. A VM whose name starts with an alias from the hosts file, such as
# m1-vm1, runs on that host, and tart runs there over SSH. Other VMs run on this Mac.
vm_host=$(awk -v alias="${vm%%-*}" '$1 == alias { print $2 }' "$(dirname "${BASH_SOURCE[0]}")/hosts" 2> /dev/null)

# The remote shell splits its command line again, so each argument crosses quoted. The C locale makes %q escape every
# non-ASCII byte, so the command crosses as plain ASCII.
remote_args() (
  LC_ALL=C
  printf '%q ' "$@"
)

tart_vm() {
  if [ -z "$vm_host" ]; then
    tart "$@"
    return
  fi
  ssh -T -o BatchMode=yes -o ConnectTimeout=10 "$vm_host" "~/bin/tart $(remote_args "$@")"
}
