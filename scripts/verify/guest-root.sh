# Sourced by the verify scripts. Guest-side verify data lives here, not in the guest's /tmp, which macOS clears at
# boot, so a VM that crashes and restarts keeps the lanes' data folders, seeded files, and logs.
# <root>/bin and the driver's scratch files are shared; <root>/lanes/<lane> is one lane's, and teardown deletes it.
# Code that runs in the guest from <root>/bin (helmctl.swift, claude-stub.sh) takes the root as its bin's parent.
vm=${HELM_VM:-helm-vm}
source "$(dirname "${BASH_SOURCE[0]}")/vm-host.sh"
guest_root=$guest_home/helm-verify
