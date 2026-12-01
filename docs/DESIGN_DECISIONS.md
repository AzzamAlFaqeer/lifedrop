# Design decisions

Why the project looks the way it does, in plain terms. Each entry names the
decision, the alternatives I weighed, and the reason I chose this one.

## One backend API, one Flutter app

The app and the API are separate projects in one repository. The API is the
only component that talks to the database, which keeps every privacy rule in
one place and reviewable. The Flutter app never sees a query or another
user's record directly; it only calls endpoints that already filter by
ownership and consent.

## Privacy is enforced by the server, not the client

Search returns only a first name, blood group, city, and a self-written
availability note. There is no endpoint that returns a phone number. Phone
numbers are exchanged only inside a conversation, only when each side
explicitly shares theirs, and the share is one-way and irreversible. Anything
the client could hide could also be extracted from the network traffic, so
the restriction lives in the queries themselves.

## Blood-group matching is a search aid, never a medical answer

Donor search filters by compatible blood groups because that is simple set
logic from a well-known table. The app never computes medical eligibility:
the profile and the donation log say plainly that the hospital alone decides
eligibility. The "last donation" fields are self-reported reminders, and the
reminder feature is framed as a personal reminder, not a medical judgement.
That keeps the app honest about what software can claim.

## PostgreSQL with plain SQL migrations

The API is Express with numbered SQL migration files, no ORM. For a project
this size, plain SQL keeps the schema readable in one file per change and
makes reviews easy: every table, index and constraint is visible. The trade
is writing joins by hand, which I accept because the queries are the privacy
boundary and I want them explicit.

## pg-mem for tests and the dev server

Tests run against an in-memory PostgreSQL (pg-mem), so the whole API suite
runs anywhere Node runs, with no database install and no shared state. The
same mechanism powers a dev server with synthetic seed data, which is how
every screenshot in this repo was produced without touching real data. The
one real difference found this way (Postgres allows GROUP BY on the primary
key alone; pg-mem needs the full column list) is fixed in the query, which is
correct on both. The compose file runs the same code against real Postgres
for staging.

## Flutter with Riverpod and go_router

One codebase covers Android and web, which matters for a blood-donation app
because donors should not need to install anything to respond. Riverpod keeps
state explicit and testable; go_router gives deep links, so a notification
can open the exact conversation. The whole interface is Arabic-first RTL.

## Thin typed API client

The app has one small client class with a method per endpoint. It centralizes
the token header and error shape, and it means a screen never builds a URL or
parses a raw response. Widget tests replace it with a fake and assert what a
screen shows, which is how the privacy rule "no phone number in search" is
tested.

## Badges are milestone rules, stored once

Badges are pure functions of the self-reported donation count (1/5/10/25/50)
plus a one-time badge for the first accepted request. Awarding is an
idempotent insert on (user, badge), so it can be retried safely and can never
double-award. The catalog lives in code, not the database, because the rules
are product decisions that belong in review, and there is no need to edit
them at runtime.

## Reports resolve targets on the server

A report can name a user, a case, or a conversation. When only a conversation
is named, the server derives the reported party and confirms the reporter is
a participant, so the client cannot report through someone else's
conversation. The moderator inbox is a separate role flag checked on the
server for every read and write; the app merely hides the entry point for
non-moderators.

## Verification style

Automated tests cover the API rules (26 tests) and the app's screens
(7 widget tests). On top of that, the whole flow was exercised in a real
browser against the dev server, with screenshots kept as evidence. Anything
not verified this way is listed openly in PROJECT_STATUS.md rather than
claimed.
