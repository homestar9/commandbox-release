# commandbox-release

![commandbox-release logo](https://raw.githubusercontent.com/homestar9/commandbox-release/refs/heads/master/commandbox-release-logo.avif)

`commandbox-release` builds and publishes CFML modules and web apps. It adds `box release`
commands to [CommandBox](https://www.ortussolutions.com/products/commandbox).

The commands can change your project's version, add a version and date to its release notes,
run TestBox tests, and build a zip file. They publish to GitHub, ForgeBox, or both. Each project
keeps its settings in `release.json` in the project's root folder.

## What you need

Install [CommandBox](https://www.ortussolutions.com/products/commandbox) and
[Git](https://git-scm.com/). Run the examples below in your terminal.

Your project needs a Git repository with a remote named `origin`. This is the repository that
release commands get commits from and push commits and tags to. For GitHub releases, this
remote must point to the project's GitHub repository. If your remote has another name, set
`remote` in `release.json`. This README says `origin` for that remote.

You will choose where to publish and whether to run tests during setup:

- To publish to GitHub, install [GitHub CLI](https://cli.github.com/) and sign in with
  `gh auth login`.
- To publish to ForgeBox, use a ForgeBox account and sign in with `box forgebox login`.
- To run tests, provide the path or URL of your project's TestBox runner. Start the test
  server before releasing, or configure the module to start servers for you under [Test more than one CFML
  engine](#test-more-than-one-cfml-engine). A CFML engine, such as Lucee or Adobe ColdFusion,
  runs your CFML code. If your tests run inside CommandBox without a server, use a test command
  instead. See [Run the tests with a CommandBox command](#run-the-tests-with-a-commandbox-command).

## Install

```bash
box install commandbox-release
```

Update it later with:

```bash
box update commandbox-release --system
```

## Set up a project

Go to the project's root folder and run:

```bash
box release init
```

Answer the questions about publishing and tests. If the project has no `box.json`, setup
offers to create it. That file describes your package and stores its version.

Setup creates `release.json` and creates `CHANGELOG.md` if needed. It also updates two files:

- `box.json`: adds file patterns to the `ignore` list to keep development files out of the package.
- `.gitignore`: adds `.tmp/` and `.artifacts/` so Git ignores the generated build files.

Open `release.json` and check these settings before releasing:

- `branch`: your production branch, usually `main` or `master`. This is the branch you publish
  stable versions from. In a Gitflow project, use the production branch rather than `develop`.
  To publish alpha or beta versions from `develop` too, see
  [Publish prereleases from develop](#publish-prereleases-from-develop).
- `publish.github` and `publish.forgebox`: where to publish. Sign in to each service you enable.
- `runTests`, `testRunner`, and `testCommand`: whether to run tests, and how. `testRunner` is
  the TestBox runner on a web server. Use a path, such as `/tests/runner.cfm`, for the project's
  CommandBox server, or a full URL. See [Choose the test runner](#choose-the-test-runner).
  `testCommand` is a CommandBox command, such as
  `run-script test`, that runs the tests without a server. Use `runTests: false` when another
  system already runs your tests.

Modules publish to GitHub and ForgeBox by default. Web apps publish to GitHub by default.
Setup treats a project as a module when `box.json` has a module type, such as `modules` or
`commandbox-modules`, or the project has `ModuleConfig.cfc` in its root folder.

Review the `box.json` ignore list too. It controls which files go into the package.
The [settings reference](#settings) below explains the options.

Optional setup flags:

- `--yes` accepts the default answers without asking questions.
- `--docs` copies the release guide to `RELEASE.md` in your project.
- `--ci` copies a GitHub Actions workflow to `.github/workflows/release.yml`. That workflow
  publishes when you push a version tag. Use it instead of publishing from your computer.

You can run setup again. It keeps existing files unless you use `--force`.

### The ColdBox template's postInstall script

ColdBox app templates add this script to `box.json`:

```json
"postInstall": "pathExists .env || cp .env.example .env && package set ignore=[]"
```

CommandBox runs the commands in order, so `package set ignore=[]` runs even when `.env`
exists. Each `box install` that runs the script empties the ignore list that setup adds. On a
server, the script can also copy `.env.example` to `.env`, with blank values, next to the real file.

Setup asks whether to remove the script. Answer `y` to remove it. Then commit `box.json`. To
create `.env` on a new clone, run `cp .env.example .env` in box. With `--yes`, or when nobody
can answer, setup keeps the script and prints a note. Setup only removes this exact script. When
another install script runs `package set ignore`, setup and `box release check` name it, and
you change it by hand.

### Update an existing project

New versions of commandbox-release may add recommended ignore patterns. These patterns keep
files out of the package. To add missing patterns to an existing project, run:

```bash
box release init --yes
```

Setup adds missing patterns to the `box.json` ignore list. Setup also adds build folders to
`.gitignore` so Git ignores the build files. Your existing patterns, `release.json`, and
changelog stay unchanged. Review the added patterns, then commit `box.json` and `.gitignore`.

`box release check` and `box release publish` list any recommended patterns that are missing.
If your package needs files that a pattern excludes, remove that pattern from `box.json`.
Missing patterns do not stop a release.

## Publish your first release

These steps publish directly from your production branch. If your project uses release
branches, follow [Gitflow releases](#gitflow-releases) instead.

1. Switch to the branch set in `release.json`. For example, if `branch` is `main`:

   ```bash
   git switch main
   ```

2. Add notes under `## [Unreleased]` in `CHANGELOG.md`. Describe what changed. For example:

   ```markdown
   ## [Unreleased]

   ### Added

   - A search form on the home page.
   ```

3. Commit the setup files and notes before publishing:

   ```bash
   git add box.json release.json CHANGELOG.md .gitignore
   git commit -m "Set up releases and add release notes"
   ```

   Commit any other changes you want in this release too. A real release stops if you have
   uncommitted changes.

4. Start the test server if your settings require one. Then check the release with a dry run:

   ```bash
   box release publish patch --dryRun
   ```

   This runs enabled tests and builds and checks the zip. It writes build files to `.tmp/`
   and `.artifacts/` by default. It does not change the version in `box.json`, edit your
   changelog, commit, publish, or push. Read the output and fix any reported problems.

5. Publish after the dry run passes:

   ```bash
   box release publish patch
   ```

   `patch` changes a version such as `1.0.0` to `1.0.1`. The command moves your release notes
   into a dated section and commits the version and changelog changes. It runs enabled tests
   again and builds the package before publishing to the services you chose.

If you want to keep the version already in `box.json` for your first release, use `none`
instead of `patch` in both commands. It dates and commits the release notes without changing
the version.

If publishing stops, follow the recovery steps in the output. If the version change was
committed but nothing was published or pushed, fix the problem and run `box release publish`
without a level. This uses the current version rather than changing it again.

## Ways to release

### Change the version and publish in one command

```bash
box release publish patch              # 1.0.0 -> 1.0.1 for a bug fix
box release publish minor              # 1.0.0 -> 1.1.0 for a new feature
box release publish major              # 1.0.0 -> 2.0.0 for a breaking change
box release publish minor beta         # 1.0.0 -> 1.1.0-beta.1 for an early version to test
```

Run these commands on your production branch, such as `main`. The command first checks Git,
the changelog, and your service sign-ins. Then it updates the branch from `origin`, changes the
version, and moves the `[Unreleased]` notes into a dated section. It commits the changes as
`Release 1.0.1`, runs the tests, and builds and checks the zip. It publishes only after those
steps pass. When GitHub publishing is enabled, it creates a version tag, pushes the branch
and tag, and creates the GitHub Release. A tag marks the commit used for a version.

Use `minor beta` to start a prerelease: a version for testing before the normal release.
If the command stops, follow its recovery instructions. Do not repeat a command with a level
after its version change has been committed.

From a prerelease, `patch`, `minor`, and `major` publish the stable version. For example, `patch`
changes `1.1.0-beta.2` to `1.1.0`. The command asks before it does that. See
[You meant to publish the next prerelease](#you-meant-to-publish-the-next-prerelease).

### Change the version and publish in separate steps

```bash
box release bump patch                 # change the version and date the release notes
git add box.json CHANGELOG.md
git commit -m "Release 1.0.1"
box release check                      # optional
box release publish --dryRun           # optional practice
box release publish                    # test, build, and publish the current version
```

`box release publish` without a level uses the version already in `box.json`. It does not
change that version.

## Gitflow releases

Gitflow uses `develop` for completed work, temporary branches to prepare releases or hotfixes,
and a production branch for published versions. A hotfix is a fix made from production.
Set `branch` in `release.json` to the production branch.

### Merge and publish in one command

On `develop`, include a version level to create a release branch and publish its changes:

```bash
box release gitflow minor --dryRun     # show the steps and build from the current branch
box release gitflow minor              # from 1.0.0: create release/1.1.0, merge, and publish
```

On an existing release branch, use `box release gitflow` without a level if the version in
`box.json` is already newer than production. Otherwise, include a level, such as
`box release gitflow minor`.

The command:

1. Checks Git, release notes, and service sign-ins.
2. Gets commits from `origin` and updates local branches when `gitSync` is enabled. If the
   current branch changes, it stops so you can run it again to check the updated files.
3. Creates a release branch if you started on `develop`.
4. Updates the version and dates the `[Unreleased]` notes when a level is used. It commits
   those files with a message such as `Release 1.1.0`.
5. Runs enabled tests on the release branch.
6. Merges into `develop` and the production branch. When the changelog is the only file with
   a merge conflict, the command combines both versions: it keeps the `[Unreleased]` notes on
   `develop` and adds the new version section. Notes that this release published are removed
   from `[Unreleased]` on `develop`, even when `develop` added notes of its own.
7. Builds and publishes from production using your settings. It runs tests again if production
   has different files from the tested release branch.
8. Pushes both branches, switches to `develop`, and deletes the release branch locally and
   on `origin`. Use `--keepBranch` to keep the release branch.

Nothing is pushed until the build passes. If the command stops before publishing or creating
a tag, follow the reported steps. Fix any code changes on the release branch and commit them.
Then run `box release gitflow` on that branch without a level. Git does not repeat merges that
are already complete. If publishing or pushing has started, use the printed recovery steps.

For a hotfix, create a `hotfix/*` branch from production and commit your fix first. Run
`box release gitflow` on that branch. The command uses the version in `box.json` if it is newer
than production. Otherwise, it makes a patch version. If `box.json` has a prerelease, such as
`1.0.0-beta.2`, it makes the next prerelease, `1.0.0-beta.3`. To finish the prerelease and
publish `1.0.0`, run `box release gitflow patch`. It merges into both `develop` and
production. If a release branch is also open, use `box release gitflow --keepBranch` to keep
the hotfix branch. After publishing, merge the hotfix branch into the release branch yourself.
If the hotfix branch was already deleted, merge the production branch into the release branch
to include the fix.

A Gitflow dry run builds from your current branch. It does not create or merge branches,
change `box.json` or the changelog, publish, or push. Its zip does not include the results of
the planned merges.

Branch names come from your Gitflow settings in Git config. GitKraken and `git flow` store
them there. The defaults are `develop`, `release/`, and `hotfix/`. The production branch comes
from `release.json` and must match your Gitflow settings when those settings specify it.

### Gitflow and a Git GUI (like GitKraken)

You can use your Git GUI to merge the release branch and create its version tag. In this example,
production is `master`, and the current version is `1.0.0`:

```text
start a release in GitKraken           # develop -> release/1.0.1
(add notes under [Unreleased])
box release bump patch                 # works on any branch; no commit
commit "Release 1.0.1" in GitKraken
finish the release in GitKraken        # merges into master and develop; creates v1.0.1
check out master in GitKraken
box release publish                    # uses v1.0.1 and pushes master and the tag if needed
```

`box release publish` does not push `develop`. Push it from your Git GUI.

For a hotfix, use a `hotfix/*` branch in the same way. `box release publish patch` stops on
`release/*` and `hotfix/*` branches and shows both release options. The
[release guide](templates/RELEASE.md) also explains the `git-flow` command and pull requests.

If you finish the branch before you change the version, `master` gets a tag such as `v1.0.1`,
but `box.json` still has `1.0.0`. Run `box release publish` on `master`. It shows the steps that
fix this and offers to do them. See
[You finished a branch before you changed the version](#you-finished-a-branch-before-you-changed-the-version).

### Publish prereleases from develop

You can publish alpha or beta versions from `develop` while features keep changing, and keep
the production branch for stable versions. List `develop` in `release.json`:

```json
{
    "requires": "3.6.0",
    "branch": "master",
    "prereleaseBranches": ["develop"]
}
```

Then run these commands on `develop`. Each one commits the version on `develop`, builds,
publishes, tags the commit, and pushes `develop` and the tag. GitHub marks the release as a
prerelease.

```bash
box release publish preminor alpha     # 2.0.0 -> 2.1.0-alpha.1 (preid defaults to beta)
box release publish prerelease         # 2.1.0-alpha.1 -> 2.1.0-alpha.2
box release publish                    # publish the prerelease already in box.json
box release publish --dryRun           # show the steps, including git push origin develop
```

A listed branch publishes prerelease versions only. `box release publish minor` on `develop`
stops and points to `box release gitflow minor`. The production branch still publishes every
version, so nothing changes there. The list is empty by default. An older commandbox-release
ignores the setting and still refuses on `develop`, so set `requires` to `3.6.0` or newer.

To release the stable version, run `box release gitflow minor` on `develop` as usual. From
`2.1.0-alpha.3` it creates `release/2.1.0`, merges into both branches, and publishes `2.1.0`
from production. Each alpha moved its notes into its own changelog section, so write the notes
for `2.1.0` under `[Unreleased]` first. The command stops with a reminder when the section is
empty. It also asks before it finishes the prerelease. In CI, add `--finishPrerelease`.
`box release gitflow` without a level stops on `develop` while `box.json` holds an unpublished
prerelease, because that prerelease belongs on `develop`.

A hotfix during a prerelease line changes `box.json` on both branches, such as `2.0.1` on the
hotfix and `2.1.0-alpha.2` on `develop`. The merge into `develop` then conflicts on `box.json`.
`box release gitflow` cancels that merge and shows the steps, including which version to keep.

The GitHub Actions template also runs when you push a prerelease tag, so do not run
`box release publish` on your computer if you use that workflow.

## Mistakes box release can fix

box release checks for common mistakes before it changes anything. It fixes some of them by
itself. For others, it shows the fix and offers to do it.

### You finished a branch before you changed the version

You start `hotfix/1.0.1` or `release/1.1.0` and add your notes. Then you select **Finish** in
GitKraken, or run `git flow hotfix finish`, but you did not run `box release gitflow` or
`box release bump` first. Now `master` has the tag `v1.0.1`, but `box.json` still has `1.0.0`.

Run `box release publish` or `box release gitflow` on `master`. The command explains what
happened, lists the steps that fix it, and asks:

```text
Do these steps now and publish 1.0.1? [y/n]
```

Answer `y`. box release then:

1. Runs the usual release checks. If a check fails, nothing changes.
2. Creates `hotfix/1.0.1` from `master`. For a minor or major version, it creates a release
   branch, such as `release/1.1.0`.
3. Deletes the local tag `v1.0.1`.
4. Runs `box release gitflow` on the new branch. It changes the version, dates the notes, runs
   the tests, merges into `develop` and `master`, publishes, and pushes both branches. Then it
   deletes the branch.

The release tags the new merge commit, the same way it tags any release. `master` gets a second
merge commit for the branch. That is expected.

Answer `n`, or press Enter, to stop without changes. You can then run the steps yourself:

```bash
git tag -d v1.0.1
git switch -c hotfix/1.0.1
box release gitflow patch     # changes the version, merges, publishes, and pushes both branches
```

In CI or a script, nobody can answer the question. Add `--fixTag` to do the steps without asking:

```bash
box release publish --fixTag
box release gitflow --fixTag --dryRun   # shows the steps and changes nothing
```

box release does not offer the fix in these cases. The message explains what to do instead.

- The tag is already on `origin`. That version may be published. See [Common problems](#common-problems).
- The current branch is not the production branch, or the `develop` branch is missing.
- You gave a level that makes a different version, such as `box release publish minor` for
  the tag `v1.0.1`. Leave out the level to publish `1.0.1`.
- GitKraken kept `hotfix/1.0.1`, and that branch has commits that are not on `master`.

The fix also stops before it changes anything when `origin/master` has commits that the tagged
commit does not have.

### You meant to publish the next prerelease

`box.json` has `1.0.0-beta.15`. You want `1.0.0-beta.16`, but you run `box release gitflow patch`
instead of `box release gitflow prerelease`. From a prerelease, `patch`, `minor`, and `major` all
make the stable version `1.0.0`. So the command shows what will happen and asks first:

```text
  note  1.0.0-beta.15 -> 1.0.0 finishes the prerelease. 1.0.0 is a stable version.
        To publish the next prerelease instead, run: box release gitflow prerelease
Finish the prerelease and publish stable version 1.0.0? [y/n]
```

Answer `n`, or press Enter, to stop without changes. Then run the command from the note. Answer
`y` to publish `1.0.0`.

`box release publish <level>` asks the same question. A practice run (`--dryRun`) shows the
note and does not ask. `box release bump <level>` shows the note too. It does not ask, because
it publishes nothing.

In CI or a script, nobody can answer. The command stops before it changes anything. Add
`--finishPrerelease` to finish the prerelease without the question:

```bash
box release gitflow patch --finishPrerelease
```

The question comes only from a level. `box release publish` and `box release gitflow` without a
level publish the version already in `box.json`, so they do not ask. This includes the GitHub
Actions template, and the run without a level that continues a release after a failure.

A new major version, such as `1.4.2` to `2.0.0`, shows a note but does not ask. You chose
`major` on purpose.

### Develop got new notes while a branch was open

You add notes on `develop` while `release/1.1.0` or a hotfix branch is open. Then both branches
changed `[Unreleased]`. `box release gitflow` keeps the new `develop` notes under
`[Unreleased]` and removes the notes that the release published. It prints:

```text
Combined CHANGELOG.md: kept the [Unreleased] notes on develop, removed 1 note that [1.1.0] released, and added [1.1.0].
```

If you reworded a note on `develop`, the command keeps it under `[Unreleased]`. Check the
changelog on `develop` after the release.

### Other mistakes the checks catch

- **A Git GUI already made the tag.** `box release publish` uses a tag at the current commit,
  such as one from GitKraken. It pushes the tag and the production branch when `origin` does not
  have them. See [Gitflow and a Git GUI](#gitflow-and-a-git-gui-like-gitkraken).
- **The changelog has a merge conflict.** When the changelog is the only file with a conflict,
  `box release gitflow` combines both versions. See
  [Merge and publish in one command](#merge-and-publish-in-one-command).
- **The new version was already released.** `box release publish <level>` checks the new
  version's tag before it changes any files.
- **`origin` has new commits.** When `git pull` brings in new commits, the release stops before
  it builds. Run the command again to check the updated files.
- **A release stopped after publishing.** `box release resume` creates and pushes the tag and
  the GitHub Release. Do not run the full release again.

## Commands

Run these commands from any folder inside a project. `box release help` prints the same list.

| Command | What it does |
| --- | --- |
| `box release init` | Creates the release settings, changelog, and package ignore list. |
| `box release publish` | Publishes the version in `box.json`. Uses an existing tag if it points to the current commit, and pushes the branch if needed. Runs on the production branch, or on a branch in `prereleaseBranches` for a prerelease. |
| `box release publish patch` | Changes the version, commits the change, and publishes. You can also use `minor`, `major`, or a prerelease level. A branch in `prereleaseBranches` accepts prerelease levels only. |
| `box release publish --dryRun` | Builds the zip without committing, publishing, or pushing. |
| `box release publish --skipTests` | Publishes without running the tests again. |
| `box release publish --skipHooks` | Publishes without running the `beforePublish` command. |
| `box release publish patch --finishPrerelease` | Finishes a prerelease, such as `1.0.0-beta.4` to `1.0.0`, without asking. `box release gitflow` has the same flag. Use it in CI or a script. |
| `box release publish --fixTag` | Fixes a Gitflow finish that tagged a version before `box.json` changed, without asking, and publishes that version. See [Mistakes box release can fix](#mistakes-box-release-can-fix). |
| `box release gitflow minor` | On `develop`, creates a release branch, merges it, and publishes. On a release or hotfix branch, changes the version, merges that branch, and publishes. |
| `box release gitflow` | Merges and publishes the current release or hotfix branch. Uses its version if newer than production; otherwise, a hotfix uses `patch` (or `prerelease` for a prerelease), and a release requires a level. |
| `box release bump patch` | Changes the version and dates the release notes. It does not commit. |
| `box release check` | Finds problems that would stop a release. |
| `box release test` | Runs the test command, or runs the tests once, or on each engine listed in `release.json`. |
| `box release package` | Builds and checks the zip file without publishing. |
| `box release notes` | Shows the release notes for the current version. |
| `box release resume` | Finishes a release that stopped after publishing. |

Run `box help release publish` to see all help for one command.

## Settings

The setup command creates `release.json` in the project root. Edit that file to change how
release commands work. This example publishes to both GitHub and ForgeBox and runs tests:

```json
{
    "requires": "3.0.0",
    "branch": "main",
    "changelog": "CHANGELOG.md",
    "testRunner": "/tests/runner.cfm",
    "runTests": true,
    "publish": {
        "forgebox": true,
        "github": true
    },
    "engines": []
}
```

The JSON examples below show individual settings. Update those values in your existing
`release.json`; keep the other settings you need.

### Choose the production branch

Set `branch` to the production branch, usually `main` or `master`. This branch holds published
stable versions and their tags. In a Gitflow project, do not set it to `develop` or a temporary
`release/*` branch. Setup uses Gitflow's production branch when it finds one. Check the value
in the new file before your first release. To publish prereleases from `develop` as well, list
it in `prereleaseBranches`. See
[Publish prereleases from develop](#publish-prereleases-from-develop).

### Publish to GitHub but not ForgeBox

```json
{
    "publish": {
        "forgebox": false,
        "github": true
    }
}
```

If `release.json` does not set `publish.forgebox`, modules publish to ForgeBox and other
projects do not. Set it to `true` or `false` to choose for yourself.

### Choose the test runner

Set `testRunner` to the path of the TestBox runner on the project's CommandBox server:

```json
{
    "testRunner": "/tests/runner.cfm"
}
```

The release finds the server's address when it runs the tests, the same way
`box server open` does. So `release.json` does not repeat the port, and the port can change.
The server must have started at least once. With `engines`, each engine's address comes from
its own server JSON file, so the engines can use different ports.

The runner can also be a full URL, such as `http://127.0.0.1:60310/tests/runner.cfm`. Use a URL
when the tests run on a server that CommandBox did not start.

If `release.json` does not set `testRunner`, the release uses `testbox.runner` from `box.json`.
If that is not set either, it uses `/tests/runner.cfm`.

### Do not run tests during the build

Use this setting when another system runs the tests, such as a continuous integration (CI)
workflow:

```json
{
    "runTests": false
}
```

### Run the tests with a CommandBox command

Some projects run their tests inside CommandBox, not on a web server. A CommandBox module
often does this with `box run-script test`. Set `testCommand` to that command:

```json
{
    "runTests": true,
    "testCommand": "run-script test",
    "engines": []
}
```

The release runs `box run-script test` in a new process from the project root. You can leave
out `box`. The command's output shows while it runs. If the command fails, the release stops
the same way it stops for failing tests. A command fails when it exits with an error, for
example because a spec failed. `--skipTests` skips the command.

With `testCommand`, the release does not use `testRunner` and does not need a test server.
The command cannot test each engine, because it does not start servers. If `release.json`
sets both `testCommand` and `engines`, release commands stop with an error.

The command runs in a new `box` process, so `box` must be on your PATH. A test runner for a
CommandBox module often unloads that module and loads the working copy. Inside the release's
own CommandBox, it could unload commandbox-release in the middle of the release. A new process
keeps the release safe from those changes.

`box release init` suggests `run-script test` for a CommandBox module when `box.json` has a
`test` script and no TestBox runner URL.

### Run a command before publishing

A release can run a CommandBox command after the tests and the build pass and before anything
is published or pushed. Set it in `hooks.beforePublish`:

```json
{
    "hooks": {
        "beforePublish": "deploybot env push --yes"
    }
}
```

`box release publish` and `box release gitflow` run the command. It runs in a new `box`
process from the project root, the same way as `testCommand`. You can leave out `box`. The
command's output shows while it runs. If the command fails, the release stops and nothing is
published or pushed. A command fails when it exits with an error.

- A practice run (`--dryRun`) shows the command but does not run it.
- `--skipHooks` skips the command. `box release resume` never runs it.
- The command gets no input, so it cannot answer questions. Use the command's option to skip
  them, such as `--yes`.
- The release waits until the command ends. It has no time limit.
- If a later step fails, the next release runs the command again. Use a command that is safe to
  run twice.
- To run more than one command, add a script to `box.json` and use `run-script <name>`.

This setting is not the same as the `prePublish` and `postPublish` scripts in `box.json`.
CommandBox runs those scripts around its own `publish` command, which sends the package to
ForgeBox.

#### Example: send a .env file before a deploy

Some deploy tools start a deploy when a branch is pushed. A new version may need settings that
the web server does not have yet, such as a new key in `.env`. Then the deploy can fail. The
`beforePublish` command can send the settings before the release pushes the branch. The example
above uses [commandbox-deploybot](https://github.com/homestar9/commandbox-deploybot). It sends
nothing when the server already has the same settings.

Use this only when the release's push starts the deploy. Sending a `.env` file usually restarts
the site with the new settings. If you deploy later, send the settings right before you deploy
instead. Otherwise the old code runs with the new settings until the deploy.

Change settings in a way that the old and new code can both use:

- Add a new key in one release. Remove an old key in a later release.
- Do not rename a key or change what a value means in one release.

The GitHub Actions workflow template uses `skipHooks=true`. The workflow cannot read files from
your computer, such as `.env.production`. Your tag push has also already started any deploy that
runs on a push.

### Keep files out of the package

The package includes project files unless a pattern in the `box.json` `ignore` list leaves
them out. A pattern is a rule that matches file paths. ForgeBox uses the same list, so both
packages exclude the same files. Setup adds common patterns. You can edit the list at any time.

```json
{
    "ignore": [
        "**/.*",
        "/tests/",
        "/test-harness/",
        "/server*.json",
        "**/*.bak"
    ]
}
```

Here is how the patterns match paths:

- `/tests/` starts with a slash, so it matches only the `tests` folder in the project root.
- `temp/` has no leading slash, so it matches a folder named `temp` at every depth.
- `**/*.bak` matches every `.bak` file at every depth.
- `!/.htaccess` keeps a file that an earlier pattern removed. Web apps use this to include
  `.htaccess` and `.well-known/` while `**/.*` removes the other hidden files.

The package also leaves out `.git`, `.gitignore`, `release.json`, `.tmp`, and `.artifacts`.
The build does not use `.gitignore` to choose package files. For example, `.gitignore` may
exclude build output, such as `includes/build/`, that the running project needs. The build
stops if the `box.json` ignore list excludes `box.json`, or `ModuleConfig.cfc` when the
project has one.

The package leaves out `coldbox/`, `modules/`, and `testbox/` too. `box install` creates these
folders from the dependencies in `box.json`, so run `box install` on the server after a deploy.
Only `box install` should write to `modules/`. Keep your app's own modules in `modules_app/`,
which the package includes. To ship one of these folders, add a pattern that keeps it to the
ignore list, such as `"!/coldbox/"`.

The build also stops if the package contains a `.env` file, such as `.env` or
`.env.production`. These files can hold passwords and keys. Example files are allowed:
`.env.example`, `.env.sample`, `.env.template`, and `.env.dist`. The `**/.*` pattern that setup
adds leaves out all `.env` files.

The archive patterns that setup adds, such as `**/*.zip`, also leave out an archive that a
program needs when it runs. To ship one, add a pattern that keeps it, such as `"!/bin/lib.zip"`.

After the build creates the zip, it compares each file in the zip with the project file. The
build stops and names the files when one differs or is missing. The files that `tokenFiles`
lists are compared with the temporary build folder, because the build may replace tokens in
them. See [Add the version to your files](#add-the-version-to-your-files).

### Add the version to your files

The build can write the version into the package, so the running code can show it. Put a token
where the version belongs. A token is a short piece of text that the build replaces.

| Token | The build replaces it with |
| --- | --- |
| `@build.version@` | The version, such as `1.4.0`. |
| `@build.number@` | The build ID. This is the short Git commit hash, such as `abc1234`. |

A module usually puts both tokens in `ModuleConfig.cfc`:

```cfml
this.version = "@build.version@+@build.number@";
```

The package then has `this.version = "1.4.0+abc1234";`. Your project files keep the tokens.

A build from a branch that cannot publish the version writes `-snapshot` in place of
`+@build.number@`, such as `1.4.0-snapshot`.

The build replaces tokens only in the files that `tokenFiles` lists. The default is `box.json`,
`ModuleConfig.cfc`, and `ModuleConfig.bx` in the project root. To use a token in another file,
list every file:

```json
{
    "tokenFiles": [
        "/box.json",
        "/ModuleConfig.cfc",
        "/includes/version.txt"
    ]
}
```

- The patterns follow the same rules as the `box.json` ignore list. See
  [Keep files out of the package](#keep-files-out-of-the-package).
- `[]` replaces no tokens.
- `["**"]` replaces tokens in every packaged file. Versions before 3.10.0 did this.
- The build prints the files it changed. It changes only the token text. Every other byte in
  the file stays the same.
- When another packaged file contains a token, the build prints a warning and does not change
  that file.

### Test more than one CFML engine

During setup, the command finds `server.json` and `server-*.json` files in the project root.
It adds each server to `engines` in filename order. Remove servers you do not want to test.

```json
{
    "engines": [
        { "name": "Lucee 5", "configFile": "server-lucee@5.json" },
        { "name": "Adobe 2023", "configFile": "server-adobe@2023.json" }
    ]
}
```

`box release test` starts each engine, runs the tests, and stops the engine before starting
the next one. When `testRunner` is a path, the command reads each engine's port after the
engine starts, so each server JSON file can use its own port. It tries every engine even if one fails. It reports an error at the end if any
engine failed.

When tests fail, the command lists each failed test as `bundle > suite > spec -- message`.
Here, a bundle is a test file, a suite is a group of tests, and a spec is one test.
When testing several engines, the final results group failed tests by engine.

### Stop the tests at the first failure

The release commands use TestBox's `eagerFailure` option to ask the runner to stop after the
first test file that has a failure. The rest of that file still runs. Later files are skipped.

The standard TestBox runner ignores this option and always runs every test. To use it, copy
`testbox/system/runners/HTMLRunner.cfm` into your `tests` folder, include the copy from
`tests/runner.cfm`, and change two lines in the copy:

```cfml
<!--- Add next to the other cfparam tags --->
<cfparam name="url.eagerFailure" default="false" type="boolean">

<!--- Pass the option to TestBox --->
results = testbox.run( reporter=url.reporter, eagerFailure=url.eagerFailure )
```

A custom runner that calls `testbox.run()` itself needs only the `eagerFailure` argument. Other
tools that call the runner without `eagerFailure=true` still run every test.

### Other settings

| Setting | Default | What it does |
| --- | --- | --- |
| `requires` | the version that created the file | The oldest commandbox-release version this project can use. Commands stop and show how to update if your installed version is too old. |
| `prereleaseBranches` | `[]` | Branches that may publish prerelease versions with `box release publish`, such as `["develop"]`. Stable versions still publish from `branch`. See [Publish prereleases from develop](#publish-prereleases-from-develop). |
| `tagPrefix` | `v` | The text before the version in tag names. |
| `remote` | `origin` | The Git remote that release commands get commits from and push to. |
| `gitSync` | `true` | Gets new commits from the remote before a release, without making a merge commit. |
| `requireCleanTree` | `true` | Stops a release when there are uncommitted changes. |
| `tokenFiles` | `["/box.json", "/ModuleConfig.cfc", "/ModuleConfig.bx"]` | The packaged files where the build replaces `@build.version@` and `@build.number@`. See [Add the version to your files](#add-the-version-to-your-files). |
| `stagingDir` | `.tmp` | The temporary build folder. |
| `artifactsDir` | `.artifacts` | Where the zip and checksum files are written. |
| `coldboxMapping` | `test-harness/coldbox` | The folder used for the `coldbox` mapping during the build, if the folder exists. |
| `warmup` | `{ "attempts": 60, "delaySeconds": 5 }` | How often `release test` checks whether each engine is ready. |
| `hooks` | `{ "beforePublish": "" }` | A CommandBox command to run before publishing. See [Run a command before publishing](#run-a-command-before-publishing). |

## Common problems

Some mistakes have an automatic fix. See [Mistakes box release can fix](#mistakes-box-release-can-fix).

| Message | How to fix it |
| --- | --- |
| `Command "release" cannot be resolved` | Install the module in this CommandBox with `box install commandbox-release`. |
| `No box.json file was found` | Run the command from inside a CommandBox project, or run `box release init` to create one. |
| `This project requires commandbox-release X or newer` | Run `box update commandbox-release --system`. |
| `You have uncommitted changes` | Commit or stash the changes, and then run the command again. |
| `You are on a Gitflow release branch` | Run `box release gitflow` on that branch if its version is newer than production. Otherwise, include a level, such as `box release gitflow patch`. See [Gitflow releases](#gitflow-releases) for the GitKraken option. |
| `develop can publish only prerelease versions` | The branch is in `prereleaseBranches`, and the version is stable. Use a prerelease level, such as `box release publish preminor alpha`, or release the stable version with `box release gitflow minor`. |
| `box release publish <level> must run from production branch` | Switch to the production branch. To publish a prerelease from this branch instead, add it to `prereleaseBranches` in `release.json`. |
| `... could not be merged into develop` | Switch to `develop`, merge the release or hotfix branch, fix the conflicts, and commit. Switch back to the release or hotfix branch and run `box release gitflow` without a level. The command combines a changelog conflict by itself. When it cannot, the message names the part of the changelog that changed on both branches. |
| `The test server ... did not answer` | Start the project's test server. You can also correct `testRunner` or set `runTests` to `false` when tests run somewhere else. If the tests run without a server, set `testCommand`. |
| `testRunner is the path ..., but no server has started` | Start the project's server once with `box server start`, so CommandBox knows its address. You can also set `testRunner` to a full URL. |
| `The test command failed: box ...` | Read the command's output above the error, or run the same command in the project root. Fix the tests, or use `--skipTests` when the same files already passed. |
| `The test command did not start because box was not found` | Add the CommandBox folder to PATH, and then open a new terminal. |
| `release.json has both testCommand and engines` | Remove `engines` to use the test command. Remove `testCommand` to test each engine. |
| `The beforePublish command failed: box ...` | Read the command's output above the error, or run the same command in the project root. Fix the problem, or use `--skipHooks` to release without it. |
| `release.json hooks has an unknown hook` | Check the spelling. `beforePublish` is the only hook. |
| `The package contains .env...` | Add `"**/.env*"` to the `box.json` ignore list. To keep an example file, also add `"!/.env.example"` after it. If the message names a `box.json` script, remove that script first. See [The ColdBox template's postInstall script](#the-coldbox-templates-postinstall-script). |
| The `box.json` ignore list is empty after `box install` | An install script runs `package set ignore`. `box release check` names it. Run `box release init` and answer `y` to remove the ColdBox template's script. Change any other script by hand. Then run `box release init --yes` to add the patterns again. |
| `Could not find the GitHub CLI` | Install `gh`, open a new terminal, and run `gh auth login`. |
| `The "## [Unreleased]" section ... is empty` | Add notes under `[Unreleased]`, and then run the command again. |
| `These packaged files differ from the project` | The build changed a packaged file, or the file changed while the build ran. Build again. If a file changes often, such as a log, add it to the `box.json` ignore list. To let the build replace tokens in a file, add it to `tokenFiles` in `release.json`. |
| `The zip is incomplete` or `The zip has files that the temporary folder does not have` | The zip and the temporary build folder do not hold the same files. Check that no other program writes to `.tmp` during the build, then build again. |
| `The package is missing box.json` or `ModuleConfig.cfc` | Remove the `box.json` ignore pattern that excludes the required file. |
| `These files contain a build token, but tokenFiles does not list them` | The build replaces `@build.version@` and `@build.number@` only in the `tokenFiles` files. Add the file to `tokenFiles` in `release.json` to replace its tokens. If the file only shows the token text, such as a guide, you do not need to change anything. The warning does not stop the build. |
| `The package contains node_modules` | The package includes a `node_modules` folder with Node.js dependencies. Add `/node_modules/` to the `box.json` ignore list, or run `box release init --yes`. |
| `The package is ... MB` | The zip is larger than 50 MB. Add large folders your package does not need to the `box.json` ignore list. These may include uploads, media, or build output. The package already leaves out `coldbox/`, `modules/`, and `testbox/`. The warning does not stop the build. |
| `Tag v1.2.3 already exists on origin` | That version was already released. Change the version before trying again. |
| `Tag v1.2.3 points to a different commit on origin` | The local and remote tags point to different commits. Do not move the published tag. Check the release history or use a new version. |
| `Tag v1.2.3 is on this commit, but box.json still has version 1.2.2` | A Gitflow finish tagged the version before box.json changed. Answer `y` when the command offers to fix it, or add `--fixTag`. You can also follow the steps in the message. See [You finished a branch before you changed the version](#you-finished-a-branch-before-you-changed-the-version). |
| `Nobody can answer the question here. To publish X, add --finishPrerelease` | The level finishes a prerelease. To publish the next prerelease instead, use `prerelease`. To publish the stable version, add `--finishPrerelease`. |
| `Version X is committed locally and nothing was published` | Fix the problem in the message. Then run `box release publish` without a level. |
| `release.json contains invalid JSON` | Check for missing quotes, extra commas, or backslashes that must be doubled. |

Run `box release check` when you do not know what is wrong. It reports release problems
without changing the project.

## Develop commandbox-release

Install the development dependencies and run the tests:

```bash
box install
box run-script test          # the full suite
box run-script test:fast     # unit tests only, under a minute
```

The test runner loads this working copy as the `commandbox-release` module. It uses a separate
CommandBox installation, so a globally installed version does not affect the tests. Unit
tests check version rules, changelogs, settings, project lookup, and ignore patterns.
Integration tests create temporary projects in `.test-work/`. They run real commands through
`tests/support/Invoke.cfc` and use a local Git remote. They do not publish to ForgeBox or
GitHub. Each integration bundle starts one `box` and runs all of its commands in it, so the
full suite takes minutes instead of a new `box` start for every command.

To test the working copy as an installed module, run `box install <path to this checkout>`.
Then open a new shell. `box release help` should list the commands.

The module uses its own `box release` commands to release itself. The installed copy builds the
package, so install the working copy before a release:

1. Run `box install <path to this checkout> --force`. Without `--force`, CommandBox skips the
   install when the installed copy has the same version.
2. Open a new shell.
3. Release as usual. The build compares each packaged file with the working copy and stops
   when one differs. `release.json` sets `tokenFiles` to `[]`, so the build changes no file.

Files in `commands/release/` receive command arguments. Files in `models/` do the release
work. Rules that do not need CommandBox have their own model components.

## More information

- [Detailed release guide](templates/RELEASE.md)
- [Optional GitHub Actions workflow](templates/github-release.yml). It publishes when you push a
  version tag. If you use it, do not also run `box release publish` on your computer. Run
  `box release bump`, commit, and push the tag instead.
- [Changelog](CHANGELOG.md)
- [MIT License](LICENSE)
