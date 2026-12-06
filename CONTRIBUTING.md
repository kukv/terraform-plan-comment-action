# Contributing

Thanks for taking the time to improve terraform-plan-comment-action.

## How contributions work

This repository does not accept pull requests from outside; opening one is limited to
the maintainer. There is not enough time to review them. Contributions come in through
issues instead:

1. **Open an issue** from the templates: a bug report or a feature request. A security
   issue does not belong there — see [SECURITY.md](SECURITY.md). A useful issue has the
   workflow snippet and the plan output that reproduce it, the comment you got, and, if
   you found it, the cause traced to the code.
2. **Propose a fix, if you have one.** Describe it in the issue, or link a commit or
   branch in your fork. A linked fork is read as a reference only: it is never merged or
   cherry-picked. The maintainer writes the change.
3. **The maintainer opens the pull request** if the issue is taken up, links it to the
   issue, and credits whoever supplied the analysis or fix that went in — the reporter or
   someone who commented — with a `Co-authored-by:` trailer on the commit, using their
   GitHub noreply address. Proposals that were not adopted are not credited.

Not every issue is taken up, and a fix may go in differently from the one proposed.

## Trying a fix in your fork

There are two files. `scripts/build_comment.py` turns a plan result into a markdown comment on
stdout, reading everything it needs from the environment. `action.yml` declares the inputs, runs
that script, and posts the output with `gh`. The script uses the **standard library only** —
nothing to install, nothing to build.

```bash
./tests/run.sh   # compare generated comments against the expected markdown
actionlint       # lint the workflows

# run the script on a plan you have lying around
EXITCODE=2 PLAN_JSON=plan.json PLAN_TEXT=plan.txt \
  COMMIT_SHA=0000000 RUN_URL=https://example.com \
  python3 scripts/build_comment.py
```

Keeping the script free of GitHub Actions specifics is deliberate: it takes plain environment
variables, so you can run it by hand against a real plan and read the result before pushing.

Before you link a fix from an issue, `./tests/run.sh` and `actionlint` should pass. Say in
the issue which commands you ran and what they printed.

Keep the standard-library-only rule. An action that installs dependencies to format a comment
would make every consumer's workflow slower and its supply chain wider.

Keep the action free of a Terraform dependency. It reads the output of `terraform show`; it must
never run `terraform` itself. A second Terraform version inside the action is exactly the drift
this action exists to avoid.

## Changing the comment

Every change to the output needs a fixture. `tests/fixtures/<case>/expected.md` is the exact
markdown the script must produce; `tests/run.sh` diffs the two. Update the expected file in the
same commit as the change, and read the diff — it is the review of what consumers will see.
Put that diff in the issue when you propose a fix.

1. Keep the three branches of `exitcode` intact: `0` (no changes), `2` (changes), anything else
   (failure). Each one must produce a comment.
2. Only `plan-json` is parsed. The text from `terraform show -no-color` is pasted into a `diff`
   block as-is — do not start parsing it.
3. Stick to the documented fields of the plan JSON (`resource_changes[].change.actions`,
   `.change.importing`, `.previous_address`). They are stable across `format_version` 1.x.
4. Keep `${{ }}` out of the script. `action.yml` maps expressions to environment variables and
   the script reads those, so it stays runnable and lintable on its own.
5. The comment body is English. Keep it that way.
6. Update both `README.md` and `README.ja.md` when inputs or behavior change.

## Use of AI

AI assistance is fine. Submitting what an AI produced without understanding it is not.

Generating a submission takes seconds; verifying one takes a person's time. Sending
unverified output moves that cost onto the maintainer and takes time away from the work
this project actually needs.

Before you open an issue or propose a fix, you are expected to have read the output,
verified it against this repository, and be able to explain and defend it. You are the
author of what you submit, whatever tool helped you write it.

Issues that appear to be unreviewed AI output — invented inputs that do not exist, a
proposed fix that does not follow from the description, boilerplate that does not engage with
this project — are **closed without notice and without individual explanation**. That
judgment is the maintainer's, and there is no appeal process; you are welcome to open a new
issue that shows your own reasoning.

Closing one does not mean the underlying point was worthless. If a closed issue contains
something useful, the maintainer may take it up as an issue raised by the maintainer,
without notice and without credit to the original submitter; the credit described in
[How contributions work](#how-contributions-work) applies to issues that are taken up, not
to ones closed under this section. Anything you submit, including a fix you describe or
link to, is licensed under the [MIT License](LICENSE), and opening an issue here means you
accept this handling.

## Maintainer notes

- CI runs on every pull request: `ci.yml` (the fixture tests) and `security.yml`
  (hidden-content scan, gitleaks, zizmor, actionlint). All of them must pass.
- Pin any GitHub Action to a full commit SHA with a `# vX.Y.Z` comment, and pin Docker
  images by digest. Renovate follows them through the `# renovate:` annotations.
- Commit messages use a `feat:` / `fix:` / `docs:` / `chore:` / `ci:` prefix.
- Release notes are generated from pull request labels per `.github/release.yaml`
  (`Impact: Breaking`, `Kind: Feature`, `Kind: Enhancement`, `Kind: Bug Fix`,
  `Kind: Dependencies`; `Meta: Release note ignored` to leave one out).
- To release, push a `vX.Y.Z` tag on `main`; `release.yml` creates the GitHub Release with
  those notes.

  ```bash
  git tag v1.0.0 && git push origin v1.0.0
  ```

  `feat:` bumps the minor, `fix:` the patch, and anything labelled `Impact: Breaking` the
  major. Consumers pin a commit SHA with the tag in a comment (`@<sha> # v1.0.0`), so tags
  are never moved or reused once pushed.

By contributing you agree that your contributions are licensed under the
[MIT License](LICENSE). Everyone taking part is expected to follow the
[Code of Conduct](CODE_OF_CONDUCT.md).
