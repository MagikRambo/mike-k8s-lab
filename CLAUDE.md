# mike-k8s-lab

Terraform and GitHub Actions for the `mike-dev-aks` AKS cluster. See
`README.md` for the layout and how changes ship, and
`docs/platform-roadmap.md` for where the platform is heading.

## Skills must match the code

`.claude/skills/spin-up-cluster/SKILL.md` repeats facts from this repo:
workflow names and steps, resource group, cluster and registry names, VM size,
OS disk, Kubernetes version, region, the nightly tear-down time, and what
survives a tear-down. Its "Facts this skill depends on" table lists the source
file for each one.

When a change touches any of those files in a way that changes one of those
facts, update the skill in the same PR, and mention it in the PR description.
Changes the skill doesn't repeat (comments, formatting, unrelated resources)
don't need a skill update.

## Conventions

- Every change goes through a PR. Terraform Plan comments on it; Terraform
  Apply runs after merge, behind the `production` environment approval.
- Environment values live in `terraform/dev/mike-dev-aks.tfvars`, not in
  variable defaults.
- The cluster is torn down nightly at 06:00 UTC. Expect it to be down, and
  use the spin-up-cluster skill to bring it back.
