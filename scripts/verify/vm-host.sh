# Sourced by vm and vmssh after they set $vm. A VM whose name starts with an alias from the hosts file, such as
# m1-vm1, runs on that host, and tart runs there over SSH. Other VMs run on this Mac.
# A hosts line with a home folder, such as m1-desk, names a real Mac's desktop: commands run there over plain SSH as
# that user, and $desktop is set.
# The home folder is the rest of the line, so it may hold spaces.
# No test VM runs on the main Mac, so a call that names no VM fails instead of falling back to one.
if [ -z "${vm:-}" ]; then
  lanes=$(awk '{ sub(/#.*/, "") } NF { printf "%s%s", sep, $1; sep = ", " }' "$(dirname "${BASH_SOURCE[0]}")/pool" 2> /dev/null)
  echo "$(basename "$0"): HELM_VM is not set; name a VM from scripts/verify/pool ($lanes), such as HELM_VM=m1-vm1" >&2
  exit 2
fi
read -r vm_host guest_home < <(awk -v vm="$vm" -v alias="${vm%%-*}" '
  $1 == vm && NF >= 3 { home = $0; sub(/^[ \t]*[^ \t]+[ \t]+[^ \t]+[ \t]+/, "", home); print $2, home; found = 1; exit }
  $1 == alias && NF == 2 { host = $2 }
  END { if (!found && host != "") print host }' "$(dirname "${BASH_SOURCE[0]}")/hosts" 2> /dev/null) || true
desktop=${guest_home:+1}
guest_home=${guest_home:-/Users/admin}

# The remote shell splits its command line again, so each argument crosses in single quotes. %q leaves a leading ~
# or = bare, and the remote zsh would expand it on the host instead of in the guest.
remote_args() {
  local arg quote="'" escaped="'\\''"
  for arg in "$@"; do printf "'%s' " "${arg//$quote/$escaped}"; done
}

tart_vm() {
  if [ -z "$vm_host" ]; then
    tart "$@"
    return
  fi
  ssh -T -o BatchMode=yes -o ConnectTimeout=10 "$vm_host" "~/bin/tart $(remote_args "$@")"
}
