# A bug on the real site during a tournament

The usual way is unchanged: main → test site → the owner's word → the real site. This note is for when that is too
slow. Every step on the real site waits for the owner's word, each time.

## Which way out

| Situation | Way out | Time |
|---|---|---|
| The bug is in one module that can be missed for a while | Admin → Modules: switch it off | seconds |
| It came with the last deploy, and that deploy did not change the database | Go back | about 2 minutes |
| It was there before, or going back would lose something needed | Urgent fix | about 12 minutes (tests 6 to 7, deploy 4 to 5) |
| The fix needs a migration, a new dependency or a change of the deploy itself | None of these: by main, as usual | |

Going back first and fixing calmly afterwards is often best.

## Go back

On GitHub: Actions → Go back → Run workflow. Real site: choose the branch `production` and the site `real`
(repository admins only). Test site: branch `main`, site `staging`. Or:

```sh
gh workflow run go-back.yml --ref production -f site=real
gh workflow run go-back.yml --ref production -f site=real -f version=<commit>
gh workflow run go-back.yml --ref main -f site=staging
```

Without a version it takes the one before the version now running, by history: run twice, it goes back two. A version
can also be a newer one, to undo a going back. Two cases where the version must be written: after a Go back that ended
red (it may have worked, and a second one would go one further), and when the deploy before the last one failed (its
version is still on the server, but never worked). The list of what the server has is in the run's log.

Never cancel a deploy that is running: it leaves a lock behind (below). Go back waits for it by itself.

What it checks, in order:

1. the branch belongs to that site, and for the real site the person is a repository admin;
2. the server still has the version. Only the server is asked. Kamal keeps the last 5 stopped containers of each site;
3. `db/migrate` and the schema files are the same in both versions. The database itself never goes back. If they
   differ, it stops and lists the files; tick "Go back even if the database changed" only if the older code can work
   with the newer database (a column or table that was only added is usually fine; not when the newer version wrote
   notifications about a new kind of row: before going back past the notices of 2026-12-26 with one sent under the bell,
   run `Notification.where(subject_type: "Announcement").delete_all`, or every page with the bell fails for whoever
   got it);
4. afterwards, that the server really runs that version and `/up` answers 200 (`kamal rollback` ends green even when it
   did nothing).

A version whose start fails does not stop the site: Kamal stops the one running only after the new one answers.

Good to know:

- Kamal starts a new container from the old image with **today's** settings, secrets and addresses, not the old ones.
- The Discord bot's commands are registered again by the version that is running.
- The branch does not move. `production` still points to the newer commit: Actions → Deploy → Run workflow (branch
  `production`), or the next push, puts the newer code on again. On the test site the next merge to main does it.

## Urgent fix

1. Cut the branch from production, never from main, and commit only the fix, with its test:

   ```sh
   git fetch origin
   git switch -c urgent/<name> origin/production
   git push -u origin urgent/<name>
   ```

   CI starts on the push and tests exactly this commit. Its job `urgent_rules` tells in the first minute if the branch
   breaks a rule. A pull request's run does not count: it tests the merge with main.

   After a Go back, `origin/production` is still the version that was left: the fix puts it on again, with whatever was
   wrong in it. Correct or `git revert` that on the same branch.

2. While CI runs, take a backup:

   ```sh
   ssh root@<server> /opt/grindin-station/bin/backup
   ```

3. Wait for that CI run to end green, and note the commit it tested:

   ```sh
   gh run list --workflow ci.yml --branch urgent/<name> --event push --json databaseId,headSha,status,conclusion
   gh run watch <databaseId>
   ```

4. The owner reads what goes out and asks production's own copy of the guard. The checks on the branch run the
   branch's own files, so they alone prove nothing about a commit somebody else wrote:

   ```sh
   commit=<the full headSha>
   git fetch origin
   git diff origin/production "$commit"
   git switch --detach origin/production
   GITHUB_REPOSITORY=$(gh repo view --json nameWithOwner --jq .nameWithOwner) bin/deploy-gate "$commit"
   ```

5. On the owner's word, production moves to that commit. Always the commit, never the branch's name (somebody may have
   pushed to it since), and without `--force`:

   ```sh
   git push origin "$commit":refs/heads/production
   ```

6. Watch the Deploy run, then look at the page that had the bug.

The deploy (`bin/deploy-gate`) goes on only when:

- the person is a repository admin;
- the commit contains what the real site has: the commit of the last Deploy run that finished green (and, on a push,
  the commit production had before);
- it adds at most 5 commits to that, none of them a merge, and none from main;
- it changes nothing in `db/`, `bin/`, `vendor/`, `.github/`, `.kamal/`, `config/deploy*`, `config/credentials*`,
  `config/postgres/`, `config/features.yml`, `config/database.yml`, `config/importmap.rb`, `Dockerfile`,
  `.dockerignore`, `Gemfile*`, `.ruby-version`, `package*.json`;
- the CI run of the push of that commit ended green, with all five checks.

## The same day: bring the fix to main

Use another branch and merge what is really on the site, `production`:

```sh
git fetch origin
git switch -c bring/<name> origin/main
git merge --no-ff origin/production
git push -u origin bring/<name>
gh pr create --base main
gh pr merge --merge --auto   # a merge commit, by itself once the checks are green; not squash, not rebase
```

If git reports a conflict, resolve it and `git commit`: no rebase, no cherry-pick. If main moves before the checks end,
`gh pr update-branch` and wait again.

Until main contains that very commit, every deploy from main to the real site is refused, so the fix cannot be lost.
To check: `git merge-base --is-ancestor origin/production origin/main && echo "main has it"`. If it was squashed by
mistake, do these steps once more: the second pull request changes no file, but brings the commit.

## When the guard refuses

- **"does not contain … not on main yet"**: the last urgent fix still has to go to main (above).
- **"carries commits of main"**: the branch was cut from main; cut it again from `origin/production`. If it was cut from
  production, the last release did not go out (next section).
- **"moved production by force"**: production went to a commit without the one it had. Push the commit it had again
  (`--force`), then move forward from there.
- To repeat a deploy use Run workflow, not Re-run on the last green run: while a green run is repeated, or if the repeat
  fails, it no longer counts as the last green one.
- To take a change off the real site for good, `git revert` it on an urgent branch; production only moves forward.

## The last release did not go out

Its Deploy run ended red, so `production` is ahead of the site and an urgent branch cut from it is refused.

- First Actions → Deploy → Run workflow (branch `production`). If it ends green, re-run the failed job of the urgent
  branch's CI (`gh run rerun <databaseId> --failed`) and go on.
- If that release cannot start, the owner takes `production` back to the last green deploy. Its Deploy run
  ends red on purpose and does not touch the site. Nowhere else is `--force` used, except to undo one.

  ```sh
  live=<the last green deploy, named in the refusal>
  git push --force origin "$live":refs/heads/production
  ```

  Then the usual steps, from 1. The release goes out again later, from main, once corrected.

## When CI is red for something that is not the fix

- One part red in a test that has nothing to do with the fix: `gh run rerun <databaseId> --failed` runs only that part
  again, about 6 minutes.
- `scan_ruby` names a new advisory for a gem: the gem itself cannot change by this way. On the owner's word, add
  `.bundler-audit.yml` to the urgent branch with the advisory's id; the same day the gem's update goes to main and the
  file goes away:

  ```yaml
  ignore:
    - CVE-0000-00000
  ```

- `scan_js` has no such list: that fix goes by main.

## The lock

Kamal lets one deploy at a time touch a site, with a folder on the server. A deploy that was cancelled, or that lost its
connection at the wrong moment, leaves it there, and then every Deploy and Go back stops with "Deploy lock found". When
no Deploy or Go back is running on GitHub (test site: `lock-grindin-station-staging`):

```sh
ssh root@<server> 'rm -r .kamal/lock-grindin-station'
```

Then run Go back or Deploy again.

## From when it works

The workflow files that run are those of the commit pushed. The urgent way and Go back on the real site work only once
this change itself is there, by the usual way; on the test site Go back works as soon as it is on main.
