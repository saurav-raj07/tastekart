# TasteKart Development Instructions

## Git handoff

Whenever you make code changes:

1. Validate the changes where practical.
2. Provide a relevant Git commit message.
3. Provide copy-paste-ready commands to stage and commit the changes.
4. Provide the command to push the current branch.

Do not run `git commit` or `git push` automatically unless explicitly requested.

Use this format in the final response:

```bash
git add <changed-files>
git commit -m "<relevant commit message>"
git push origin <current-branch>
```

## Validation

Run relevant checks after code changes. Common checks for this repository include:

```bash
python3 -m compileall -q backend
for file in $(rg --files frontend/scripts -g '*.js'); do node --check "$file" || exit 1; done
docker compose config --quiet
git diff --check
```

For Terraform changes, also run:

```bash
terraform fmt -check
terraform validate
```

For shell scripts, run:

```bash
bash -n <script-file>
```

Do not apply Terraform infrastructure or deploy to AWS unless explicitly requested.

## Documentation

Whenever a code change changes the process, deployment workflow, setup steps, operational behavior, or introduces a new technique, update the relevant `README.md` in the same change.

Documentation updates should explain the new behavior and include any commands or configuration required by the user. Do not leave README instructions describing the old workflow.

## Security and secrets

- Never commit `.env` files, credentials, passwords, tokens, kubeconfig files, Terraform state, or private keys.
- Do not include secret values in final responses or Git commands.
- Keep deployment credentials in AWS Secrets Manager, Jenkins credentials, or Kubernetes Secrets.
