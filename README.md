# Lock In

Lock In is a macOS app for putting in a set number of hours of focused work and tracking how you spent that time.

You pick a target (say, 8 hours of work) and the tasks you mean to finish. Lock In blocks the websites and apps you chose until the target is reached. Breaks are earned as you work, at 5 minutes per hour, and don't count toward the target. Pauses stop the clock but ask for a written reason, so the timeline you review at the end of the day explains itself. Sessions add up to a weekly target, 40 hours by default, that you can meet in whatever shifts suit you.

If your work lives in Linear issues and stacks of GitHub pull requests, Lock In can import them and lay out what has to happen in what order, with each PR's checks and review status, so you can see what's actually blocking you.

Everything stays on your Mac, in plain JSON files. There's no Lock In account, server, or analytics, and it never watches your keyboard or idle time. Linear and GitHub connections are optional and read-only.

![Focus: the work timer, earned break balance, and session controls](docs/images/focus.png)

**Work** shows the session's issues and PRs as a dependency graph, or as a nested list with each PR's status.

![Work graph: a Linear issue split into sub-issues, each with a stack of PRs and the order they merge in](docs/images/work-graph.png)

![Work list: the same issues and PRs nested by parent, with Ready, Failing, Pending, and Draft statuses](docs/images/work-list.png)

**History** charts each session's hours against its target, measures the week against the week's target, and replays how any session unfolded, from start to finish, however late it ran.

![History: a week of worked, overtime, and planned hours, with one session's timeline of work, breaks, and pauses](docs/images/history.png)

**Distractions** holds the sites and apps to block. During a session the list can only get stricter.

![Distractions: a block list of websites, including a path rule for youtube.com/shorts](docs/images/distractions.png)

Built with SwiftUI. Requires an Apple silicon Mac with macOS 14 or later.

## Get started

Install Lock In in one of two ways.

**Download a release.** Get the latest from [GitHub Releases](https://github.com/johnstonmatt/lockin/releases), unzip it, and move **Lock In.app** into `/Applications`. To add the `lockin` command, choose **Settings → Command line → Install CLI**.

**Or build from source.** This needs a Swift 6 toolchain, which comes with Xcode 16 or later. From a clone of this repository:

```sh
./install-app
open "/Applications/Lock In.app"
```

The installer also links `lockin` into `~/.local/bin`, so add that directory to your `PATH`. Updates refresh the link, but never replace a `~/.local/bin/lockin` that isn't one.

For your first session:

1. Optionally, open **Work** and choose **Add work**. Enter a task name or paste a link. You can also add work after starting a session.
2. In **Distractions**, choose websites to block.
3. Open a supported browser and click **Enable browser blocking**. Allow macOS Automation access when prompted.
4. In **Focus**, set your target hours and start the session.

The menu-bar companion keeps the timer and session controls close by. **Control–Option–Command–F** starts a session from your plan, or opens the pause prompt during one.

## Sessions and breaks

The target measures time spent working. Breaks and pauses do not count toward it, and Lock In does not monitor keyboard activity or idle time.

| Action | What happens |
| --- | --- |
| Work | Earn break time continuously: five minutes per hour by default, so two hours of work earns ten minutes. Choose 0, 5, 10, or 15 minutes per hour in **Settings → Your rhythm**. Each session keeps the rate it started with. |
| Take an earned break | Spend the balance. Return early to keep unused time; work resumes automatically when it runs out. |
| Pause | Give a written reason. The work timer and break balance both stop. |
| Reach the target | Continue into overtime, with blocking and break earnings still active. Choose **Finish session** when done. |
| End early | Choose **Start new day…** and give a reason, then review the session. |

Add, rename, or relink tasks during work, breaks, or pauses. When the session ends, review its timeline, mark tasks complete, and choose **Next session** for anything you want to carry forward. Task rollover is explicit; break credit stays with the session. Complete the review before starting another session.

**Hardcore Mode** locks preferences and prevents quitting, updating, or ending early until the work target is reached. Earned breaks and justified pauses remain available. Preferences can also be protected with a password; that password does not unlock a Hardcore session.

Sleep pauses the session. On wake, work resumes or an unfinished break continues; a pause you started yourself stays paused. Lock In checkpoints the session every ten seconds. After an unexpected exit, time after the last successful checkpoint becomes a pause.

## Weeks

A week is a target of hours to work between starting and ending it, in as many sessions as it takes, whenever they fall. Set the target on **Focus** before the week begins; the button then reads **Start week**, which starts the week and its first session. During a week it reads **Start session**. A session that runs past midnight, or a Monday shift that starts on Tuesday at 1am, counts toward the week the same as any other.

| Action | What happens |
| --- | --- |
| Take a day off | Choose a workday by its place in the week, 1 to 5, and give a reason, such as day 2 for a holiday or day 5 for a long weekend. Each day off takes a fifth of the target, so one day off makes a 40-hour week 32 hours. Days are numbered rather than dated, since your Tuesday shift may not start on a Tuesday. |
| Reach the target | Choose **End week** between sessions. Work in the meantime still counts toward the week. |
| End early | Choose **End week early…** and give a reason. |

The **This week** card on Focus shows work against the target and what's left, and the menu bar panel shows the same in a line. History's week view runs Monday to Sunday and measures the week against its target.

## Work, issues, and pull requests

**Work** shows the current session’s tasks, or the next session’s plan. Use local tasks on their own, attach ordinary links, or import a Linear issue or GitHub PR through **Add work**.

### Connect Linear and GitHub

Open **Connections** with the key button:

- **Linear:** add a personal API key with read access to the relevant teams. Lock In stores it in macOS Keychain.
- **GitHub:** install the GitHub CLI and sign in with `gh auth login`. Lock In uses its existing credentials to read GitHub.com pull requests.

Imports use read-only APIs. They do not change issues or PRs, check out branches, or store credentials in the work files.

Importing a Linear issue brings in its descendants, linked PRs, and sequencing dependencies. The root is selected for the session; its descendants remain part of the imported hierarchy. Prerequisites outside that tree appear as muted **Context** cards. Choose **Include in session** to add one to your work.

### Choose a view

**Graph View** shows nested issue groups and dependency arrows. Solid arrows represent explicit Linear blockers or GitHub stack order; dashed arrows represent inferred branch relationships. Containment does not imply sequencing. Drag empty space to pan, pinch or use +/− to zoom, and choose **Fit graph** to center the view.

**List View** nests sub-issues and PRs beneath their parent issues. Collapse groups to reduce detail, or use the PR-only filter for a flat list with parent-issue breadcrumbs.

Both views share selection, filters, group collapse state, and the details panel. Lock In remembers your view choice. Dependencies and containment are read-only: correct them in Linear or GitHub, then choose **Refresh**. Refreshing reloads source data without adding removed tasks back to the session. Failed refreshes preserve the saved graph; imports are bounded at 250 issues and 400 PRs.

### Read status separately from progress

PRs show **Draft**, **Pending**, **Failing**, **Passing**, or **Ready**, with terminal labels for merged and closed PRs. Required checks determine check status; optional checks do not. **Ready** also requires satisfied review requirements and GitHub’s confirmation that merge gates are clear. Open the PR on GitHub to inspect individual checks.

A merged PR satisfies its dependencies; a closed, unmerged PR does not. **Done for this session** records your progress locally without changing Linear or GitHub. Completed and canceled source work is not automatically selected into the session. Source statuses refresh on request.

## Blocking distractions

Website rules support domains, subdomains, paths, and exact query matching. A path covers the pages below it by whole segment: `youtube.com/shorts` blocks `/shorts/abc` but not `/shortstack`. Choose a block list, or an allow list that blocks other HTTP/S pages.

Browser blocking supports **Safari, Chrome, Brave, Edge, Vivaldi, and Arc**. It redirects matching tabs to a local focus page. Refresh that page to return to the original URL during a break; the URL is blocked again during work.

Manage browser permissions in **System Settings → Privacy & Security → Automation**. Lock In reports permission and scan failures in its protection status.

Keep these limits in mind:

- The foreground browser tab is checked every 250 ms; background tabs are swept every two seconds. Browser responsiveness affects latency, and content can load before redirection.
- Firefox, downloads, and non-browser traffic are not filtered. Lock In does not change hosts, proxy, or network settings.
- Lock In must stay running. Force-quitting it or editing local data bypasses enforcement, including Hardcore Mode.
- Rules do not support arbitrary wildcards, regular expressions, or browser-specific settings.

## Command line

Run `lockin help` for the full command reference. Quote any text containing spaces.

```sh
lockin                                  # Current session status
lockin open                             # Open the app window
lockin status --json                     # Status for scripts
lockin task add "Fix the build"
lockin start --hours 6
lockin pause "Lunch with Sam"
lockin resume
lockin break                            # Countdown; Ctrl-C returns to work early
lockin tasks                            # Task numbers for the commands below
lockin task 2 "Fix the flaky build"
lockin task done 2                      # Also: task undo 2, task rm 2
lockin event add "Deployed to staging"
lockin finish                           # End after reaching the target
lockin end "Starting a new day"          # End early with a reason
lockin history -n 14
lockin week                             # Work this week against its target
lockin week off 5 "Long weekend"         # Take workday 5 off; lockin week on 5 undoes it
lockin week end                         # End the week; give a reason before its target
```

Both **Add work** and `task add` accept `"title"`, `"link"`, or `"title - link"`. Like **Add work** in the app, `task add` imports Linear issues (including issue IDs) and GitHub PRs with their dependencies, and refreshes saved imports when adding them to a session. It waits for the import result and reports failures. Other links stay local; an optional title names the local task.

`status`, `tasks`, `history`, and `week` read `~/.lockin` directly and work while the app is closed. Session changes go through the app, which launches in the background if needed. Sessions can start without tasks. The same session rules apply: starting requires no pending review, breaks must be earned, and pauses and early ends need a reason. Reviews happen in the app.

Exit codes are `0` for success, `1` for a refusal or failure, and `2` for invalid usage.

### Record missed work

Backfill time worked before starting Lock In, while it was paused, or after you stopped it:

```sh
lockin backfill 9:00-10:30
lockin backfill 23:00-now
lockin backfill 2026-11-03T22:30-2026-11-04T01:15
lockin backfill --undo
```

An end time earlier than the start crosses midnight. Undated ranges resolve to their most recent occurrence entirely in the past; the reply confirms the dates and times used.

Within a session, backfill turns pauses into work and preserves existing work and breaks. It can move a session’s start earlier, and a finished session’s end later when the range runs past it or starts within a minute of it, so work you kept doing after finishing stays in that session. Any other range outside all sessions creates an already-reviewed session; one spanning multiple sessions is refused. Backfilled intervals appear lighter on the timeline, and work beyond the target counts as overtime. Undo removes the last backfill while preserving subsequent activity.

### Automate a session

Settings includes optional shell hooks for start, stop, overtime, break, resume, and pause. They run as your user through `/bin/zsh`, with `LOCKIN_EVENT`, `LOCKIN_PROFILE`, and `LOCKIN_MODE` available. Hooks are blank by default. There is no automatic macOS Focus toggle; a hook can invoke your own workflow or Shortcut.

The app also handles `lockin://start`, `lockin://stop`, `lockin://pause`, `lockin://break`, `lockin://resume`, `lockin://finish`, and `lockin://update`. These respect session requirements: stop opens the pause-reason prompt, and finish requires the target to be reached. Use the CLI to supply reasons, edit tasks, and receive command results.

## Updates

Choose **Lock In → Check for Updates…** or **Settings → Updates → Check for Updates…**, then **Install update** when a release is available. From the terminal:

```sh
lockin upgrade
```

The updater downloads the latest GitHub release and verifies its signature and notarization before installing it. Checking alone does not install anything. CLI upgrades do nothing if the installed version is already current or newer.

Installation pauses an active session with “Updating Lock In” and resumes it when the app reopens. A pause you started yourself stays paused. Hardcore Mode blocks installation until the target is reached. The app’s updater does not require a CLI link or `PATH` setup.

## Your data

Lock In saves JSON files in `~/.lockin`:

| File | Contents |
| --- | --- |
| `sessions/<local-start-time>.json` | One session’s target, tasks, links, work/break/pause/overtime intervals, reasons, and events. Powers History and day reviews. |
| `weeks/<local-start-time>.json` | One week’s target, days off, start and end. Its work is every work and overtime interval between them. |
| `settings.json` | Profiles, the next session’s plan, the next week’s target, pending review, and launch bookkeeping. |
| `work-graph.json` | Imported work, source relationships, and snapshots referenced by session tasks. |

Each file includes a `$schema` pointing to its definition in [`Schemas/`](Schemas). Timestamps inside files use UTC ISO 8601 with microseconds. Session and week filenames use local time to the minute, with a suffix for collisions; both are identified by their stored ID, so renaming a file is safe.

Writes are atomic. Session files are saved before week files and settings, and the open session is checkpointed every ten seconds. Quit Lock In before hand-editing its files so a save does not overwrite your edits.

An unreadable session or week file, or one from a newer format, is skipped with a warning and never overwritten. If settings cannot be read, Lock In stops saving until they are fixed. Connection credentials stay in Keychain or under the GitHub CLI’s management, separate from these files.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, architecture, testing, and release instructions.
