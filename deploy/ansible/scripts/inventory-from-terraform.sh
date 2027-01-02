#!/usr/bin/env bash

set -euo pipefail

TERRAFORM_DIR="${1:-../../terraform}"
KEY_FILE="${2:-}"
OUTPUT_FILE="${3:-inventory/hosts.yml}"

if [[ -z "$KEY_FILE" ]]; then
    echo "Usage: $0 <terraform-directory> <ssh-private-key> [inventory-output]" >&2
    exit 2
fi

JENKINS_IP="$(terraform -chdir="$TERRAFORM_DIR" output -raw jenkins_public_ip)"
MONGODB_IP="$(terraform -chdir="$TERRAFORM_DIR" output -raw mongodb_private_ip)"

mkdir -p "$(dirname "$OUTPUT_FILE")"
cat > "$OUTPUT_FILE" <<EOF
all:
  vars:
    ansible_user: ec2-user
    ansible_ssh_private_key_file: ${KEY_FILE}
  children:
    jenkins:
      hosts:
        jenkins:
          ansible_host: ${JENKINS_IP}
    mongodb:
      hosts:
        mongodb:
          ansible_host: ${MONGODB_IP}
          ansible_ssh_common_args: >-
            -o ProxyCommand="ssh -i ${KEY_FILE}
            -o IdentitiesOnly=yes -W %h:%p ec2-user@${JENKINS_IP}"
EOF

chmod 600 "$OUTPUT_FILE"
echo "Generated Ansible inventory: $OUTPUT_FILE"
