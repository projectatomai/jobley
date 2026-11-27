# Jobsley

A curated job board. Anyone can post a job. We read every one and only publish good jobs. Then we bring qualified people to them.

This repository holds the two apps. The website and API live at [jobsley.ai](https://jobsley.ai/) (for now [jobsley.pages.dev](https://jobsley.pages.dev/)).

- **Mac: the curator's desk.** The review queue (oldest first), each post in full with the rules as a checklist a person ticks by hand, Publish, Send back with a reason (then a mail draft to the poster), Approve, Unpublish, Edit wording, notes and history. Candidates per job or for any job, introductions a person makes, moderator applications and moderators. The board as everyone sees it, and Post a job.
- **iPhone and iPad.** Everyone: browse and search the board, save jobs on the device, Put me forward, Post a job. Curators and moderators paste their token in Settings to get the Review tab: the same queue, to decide on the go.
- **MCP.** `Jobsley.app/Contents/MacOS/Jobsley --mcp` is a STDIO MCP server. Agents can read the board and the queue, read the rules, tidy a post's wording and leave notes, only after "Let agents make changes" is on, and every change is logged. Agents can never approve, send back, publish or unpublish a post, and never see candidates (the API also answers `403 people_only`).

People decide everything. Nothing in Jobsley ranks, scores, filters or decides on a job or a person. Lists of people are oldest first.

Free and open source under the [MIT License](LICENSE). No ads, no paid posts, no purchases. Support is free in [our Discord](https://discord.gg/FMfeU8cypS).

## Build

```sh
brew install xcodegen
xcodegen                 # creates Jobsley.xcodeproj
open Jobsley.xcodeproj   # schemes JobsleyMac and JobsleyPhone
```

Layout: `Sources/JobsleyKit` (models, the API client, Keychain, the MCP server, the reminder rules), `Sources/JobsleyUI` (the Noticeboard theme, shared models and views), `Apps/Mac`, `Apps/iPhone`.

## Test

The tests run the API client against the real API code: jobsley-site's dev server on a fresh database with five sample jobs from made-up companies.

```sh
SITE=../jobsley-site scripts/test-api.sh
```

Point the apps at a local server with `JOBSLEY_API_BASE=http://localhost:8788` (and `JOBSLEY_TOKEN` for the local curator token), or set Server in Settings.
