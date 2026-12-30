#!/bin/bash

ap() {
  export PLAYBOOK_DIR="${PLAYBOOK_DIR:-$HOME/AnsiblePlaybook}"

  (
    cd "$PLAYBOOK_DIR"

    # WSL takes its hostname from Windows, so it may not match the inventory.
    local target="$HOSTNAME"
    if [[ $(</proc/sys/kernel/osrelease) == *[Mm]icrosoft* ]]; then
      target=deadalus
    fi

    local cmd=(ansible-playbook ansible/site.yml -l "$target" -K)

    if [ -n "$1" ]; then
      cmd+=(--tag "$1")
    fi

    # Ansible still loads DSA keys from cryptography, which warns at every run.
    export PYTHONWARNINGS="ignore:DSA is deprecated${PYTHONWARNINGS:+,$PYTHONWARNINGS}"

    printf '\033[0;36m+ %s\033[0m\n' "${cmd[*]}"
    "${cmd[@]}"
  )
}
