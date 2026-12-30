#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TERRAFORM_DIR="$REPO_ROOT/deploy/terraform"

terraform_output() {
  terraform -chdir="$TERRAFORM_DIR" output -raw "$1" 2>/dev/null
}

# Prefer explicitly supplied values. Otherwise, use the Jenkins values already
# generated and stored by the Terraform stack.
if [[ -z "${JENKINS_URL:-}" && -d "$TERRAFORM_DIR" ]]; then
  JENKINS_URL="$(terraform_output jenkins_url || true)"
fi

if [[ -z "${JENKINS_USER:-}" && -d "$TERRAFORM_DIR" ]]; then
  JENKINS_USER="$(terraform_output jenkins_admin_username || true)"
fi

if [[ -z "${JENKINS_API_TOKEN:-}" && -z "${JENKINS_PASSWORD:-}" && -d "$TERRAFORM_DIR" ]]; then
  JENKINS_PASSWORD="$(terraform_output jenkins_admin_password || true)"
fi

: "${JENKINS_URL:?Set JENKINS_URL or make the Terraform state available under deploy/terraform}"
: "${JENKINS_USER:?Set JENKINS_USER or make the Terraform state available under deploy/terraform}"

if [[ -z "${JENKINS_API_TOKEN:-}" && -z "${JENKINS_PASSWORD:-}" ]]; then
  echo "Set JENKINS_API_TOKEN, JENKINS_PASSWORD, or make the Terraform state available under deploy/terraform." >&2
  exit 1
fi

JENKINS_URL="${JENKINS_URL%/}"
JOB_NAME="${JOB_NAME:-tastekart-deployment-pipeline}"
GIT_REPOSITORY_URL="${GIT_REPOSITORY_URL:-https://github.com/saurav-raj07/tastekart.git}"
GIT_BRANCH="${GIT_BRANCH:-srmitra/microservice_feature_v0.2}"
GIT_CREDENTIALS_ID="${GIT_CREDENTIALS_ID:-}"

AUTH_SECRET="${JENKINS_API_TOKEN:-${JENKINS_PASSWORD:-}}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
CONFIG_XML="$WORK_DIR/config.xml"

export JOB_NAME GIT_REPOSITORY_URL GIT_BRANCH GIT_CREDENTIALS_ID
python3 - "$CONFIG_XML" <<'PY'
import os
import sys
import xml.etree.ElementTree as ET

output = sys.argv[1]

def text(name):
    return os.environ[name]

def element(parent, name, value=None, **attributes):
    node = ET.SubElement(parent, name, attributes)
    if value is not None:
        node.text = value
    return node

root = ET.Element("flow-definition", {"plugin": "workflow-job"})
element(root, "description", "TasteKart CI/CD pipeline created through the Jenkins REST API")
element(root, "keepDependencies", "false")
element(root, "properties")

triggers = element(root, "triggers")
scm_trigger = element(triggers, "hudson.triggers.SCMTrigger")
element(scm_trigger, "spec", "H/5 * * * *")

definition = element(root, "definition", **{
    "class": "org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition",
    "plugin": "workflow-cps",
})
scm = element(definition, "scm", **{
    "class": "hudson.plugins.git.GitSCM",
    "plugin": "git",
})
element(scm, "configVersion", "2")
remote_configs = element(scm, "userRemoteConfigs")
remote = element(remote_configs, "hudson.plugins.git.UserRemoteConfig")
element(remote, "url", text("GIT_REPOSITORY_URL"))
if os.environ.get("GIT_CREDENTIALS_ID"):
    element(remote, "credentialsId", text("GIT_CREDENTIALS_ID"))

branches = element(scm, "branches")
branch = element(branches, "hudson.plugins.git.BranchSpec")
element(branch, "name", f"*/{text('GIT_BRANCH')}")
element(scm, "doGenerateSubmoduleConfigurations", "false")
element(scm, "submoduleCfg")
extensions = element(scm, "extensions")
element(extensions, "hudson.plugins.git.extensions.impl.CleanBeforeCheckout")

element(definition, "scriptPath", "deploy/jenkins/Jenkinsfile")
element(definition, "lightweight", "true")
element(root, "disabled", "false")

ET.register_namespace("", "")
ET.ElementTree(root).write(output, encoding="utf-8", xml_declaration=True)
PY

CRUMB_JSON="$(curl -fsS --user "$JENKINS_USER:$AUTH_SECRET" \
  "$JENKINS_URL/crumbIssuer/api/json")"
CRUMB_HEADER="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["crumbRequestField"])' <<< "$CRUMB_JSON")"
CRUMB_VALUE="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["crumb"])' <<< "$CRUMB_JSON")"

API_ARGS=(
  --silent
  --show-error
  --fail-with-body
  --user "$JENKINS_USER:$AUTH_SECRET"
  --header "$CRUMB_HEADER: $CRUMB_VALUE"
)

JOB_STATUS="$(curl "${API_ARGS[@]}" -o /dev/null -w '%{http_code}' \
  "$JENKINS_URL/job/$JOB_NAME/api/json" || true)"

if [[ "$JOB_STATUS" == "200" ]]; then
  echo "Updating Jenkins Pipeline job: $JOB_NAME"
  curl "${API_ARGS[@]}" \
    --request POST \
    --header 'Content-Type: application/xml' \
    --data-binary "@$CONFIG_XML" \
    "$JENKINS_URL/job/$JOB_NAME/config.xml" >/dev/null
else
  echo "Creating Jenkins Pipeline job: $JOB_NAME"
  JOB_NAME_ENCODED="$(python3 -c 'from urllib.parse import quote; import sys; print(quote(sys.argv[1], safe=""))' "$JOB_NAME")"
  curl "${API_ARGS[@]}" \
    --request POST \
    --header 'Content-Type: application/xml' \
    --data-binary "@$CONFIG_XML" \
    "$JENKINS_URL/createItem?name=$JOB_NAME_ENCODED" >/dev/null
fi

echo "Jenkins Pipeline job '$JOB_NAME' is ready."
echo "Repository: $GIT_REPOSITORY_URL"
echo "Branch: $GIT_BRANCH"
