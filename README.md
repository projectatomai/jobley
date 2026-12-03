# Jobley

A curated job board. Anyone can post a job. We read every one and only publish good jobs. Then we bring qualified people to them.

This repository holds the two apps. The website and API live at [jobley.ai](https://jobley.ai/).

- **Mac: the curator's desk.** The review queue (oldest first), each post in full with the rules as a checklist a person ticks by hand, Publish, Send back with a reason (then a mail draft to the poster), Approve, Unpublish, Edit wording, notes and history. Candidates per job or for any job, introductions a person makes, moderator applications and moderators. The board as everyone sees it, and Post a job.
- **iPhone and iPad.** Everyone: browse and search the board, save jobs on the device, Put me forward, Post a job. Curators and moderators sign in with a passkey in Settings to get the Review tab: the same queue, to decide on the go.
- **MCP.** `Jobley.app/Contents/MacOS/Jobley --mcp` is a STDIO MCP server. Agents can read the board and the queue, read the rules, tidy a post's wording and leave notes, only after "Let agents make changes" is on, and every change is logged. Agents can never approve, send back, publish or unpublish a post, and never see candidates (the API also answers `403 people_only`).

People decide everything. Nothing in Jobley ranks, scores, filters or decides on a job or a person. Lists of people are oldest first.

Free and open source, public domain under [The Unlicense](LICENSE). No ads, no paid posts, no purchases. Help is free through the [feedback form](https://projectatom.ai/apps?app=jobley#feedback). A [Project ATOM](https://projectatom.ai/) project.

## Language: Rust first

Rust is our programming language of choice across all of our products, this one included. New apps, features, tools, services and firmware are written in Rust. Web pages may use HTML, CSS and JavaScript where a browser needs them, with Rust compiled to WebAssembly where it fits. Do not start new work in Swift or any other platform-only language.

Status: This app is written in Swift today. It is a candidate to port to Rust. Keep the working Swift code running until the port is planned; don't rewrite it piecemeal.

## Build

```sh
brew install xcodegen
xcodegen                 # creates Jobley.xcodeproj
open Jobley.xcodeproj   # schemes JobleyMac and JobleyPhone
```

Layout: `Sources/JobleyKit` (models, the API client, Keychain, the MCP server, the reminder rules), `Sources/JobleyUI` (the Noticeboard theme, shared models and views), `Apps/Mac`, `Apps/iPhone`.

## Test

The tests run the API client against the real API code: jobley-site's dev server on a fresh database with five sample jobs from made-up companies.

```sh
SITE=../jobley-site scripts/test-api.sh
```

Point the apps at a local server with `JOBLEY_API_BASE=http://localhost:8788` (and `JOBLEY_TOKEN` for the dev server's curator session), or set Server in Settings.

## Signing in: passkeys only

The curator and moderators sign in with a passkey (relying party `jobley.ai`, `webcredentials:jobley.ai` in both apps' entitlements, the association file served by jobley-site). No passwords, pasted tokens, email links or codes; recovery is a second passkey, added in Settings. A first passkey comes from a one-time setup link: the curator's from jobley-site's secret-guarded setup endpoint, a moderator's when the curator approves them (or Moderators → Setup link). Open Jobley, choose Add a passkey and paste the link. The session the sign-in returns stays in the Keychain, and the MCP server uses it.
