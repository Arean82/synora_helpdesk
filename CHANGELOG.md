1.2.0 (2026-12-26)
---
* Added GitHub Actions CI/CD workflow matrix (Redmine 7.0 / Ruby 4.0 and Redmine 6.0 / Ruby 3.3).
* Modernized global and per-project Helpdesk settings views with clean card layout and consistent styling.
* Bumped plugin version to 1.2.0.

1.1.0 (2026-12-03)
---
* Fixed a syntax error in `HelpdeskInboundController` (the `csat` action was missing) that prevented the plugin from loading.
* Fixed saving the global plugin settings wiping every per-project configuration and all CSAT ratings.
* Fixed the "Send reply to customer" checkbox never being stored on the journal, so customer e-mails were never sent.
* Fixed the notification e-mail fallback raising for new tickets (nil journal, missing `issues` helper).
* Added visibility and permission checks to escalate, merge, split, GDPR anonymize and AI draft.
* Added the `view_helpdesk` permission and mapped dashboard, reports, contacts and Test SMTP to explicit permissions.
* Restored the attachment-added and fixed-version-updated notifications dropped by the journal override.
* Fixed nil custom-value crashes on CC handling, inbound replies and missing owner-email fields.
* Replaced the GDPR e-mail regular expression with deterministic string scanning; GDPR anonymization now also redacts journal notes and the `owner-email`/`copy-to` custom fields.
* Public status and reply now require a signed, expiring access token; ticket ids can no longer be enumerated.
* Fixed report CSV export (double render / 406) and added a real first-response average; dashboard counts no longer stop at 50.
* Inbound webhook: constant-time secret comparison, 10 MB payload limit, generic error responses, and `unknown_user: accept` so external customers are accepted.
* Reply separator handling no longer builds a regular expression from administrator input.
* IMAP fetching moved from a thread inside the web process to `HelpdeskImapJob` (ActiveJob) with a cache lock; `rake redmine:helpdesk:fetch_imap` now enqueues it.
* Implemented the previously unused `reply_to`, first-response SLA and global SLA defaults; auto-priority keywords now come from the project configuration.
* Webhook now routes by recipient and refuses unrouted mail, checks the sender domain and real attachment filenames, and requires a 10 MB-limit payload.
* Test SMTP performs STARTTLS/implicit TLS and authentication with timeouts, and refuses private/loopback hosts unless allowlisted.
* Merge and escalate run in transactions; escalate validates the target project, tracker and assignee. Merge now also moves attachments.
* Backfill migration (`011`) attaches the issue custom fields to all trackers and creates missing project custom values.
* Removed the unimplemented OAuth2/XOAUTH2 and GPG/PGP settings and the unused AI API key; the ticket action is now labelled "Draft Reply".
* CSAT ratings moved out of the settings hash into the `helpdesk_csat_ratings` table (migration 012); legacy `csat_*` keys are purged.
* SMTP/IMAP passwords are no longer echoed into the settings page, are encrypted when `database_cipher_key` is configured, and can be cleared explicitly.
* Public ticket form validates the e-mail address, applies the project blacklist, throttles submissions per IP, and sends the acknowledgement with a fixed subject.
* Contacts directory now reads the `owner-email` custom field as its primary source.
* Merge also moves watchers, issue relations and time entries.
* Restored Redmine's attachment filtering by removing the overridden `add_attachments` (`mail_handler_excluded_filenames` applies again).
* Fixed the `X-Redmine-Issue-Tracker` header value and restored the `Issue-Priority` header.
* Deleted obsolete views, CI/download rake tasks and the Redmine 2.6/3.0 fixtures.
* Test suite rewritten for Redmine 7 / Rails 8.1: optional coverage, core fixtures, focused unit and functional tests.

1.0.0 (2026-11-27)
---
* **Redmine 6.0+ & 7.0+ Compatibility:** Upgraded plugin metadata (`requires_redmine >= 6.0.0`).
* **Multi-Domain Email Routing & Instant Inbound Webhook:** Added `POST /helpdesk/inbound_email` with optional `webhook_secret` verification and per-project `sender_email` / `reply_to` routing.
* **Public Customer Portals:** Added anonymous ticket submission (`GET/POST /helpdesk/public/:project_id`) and ticket status lookup (`GET /helpdesk/status`).
* **SLA Tracking & Canned Responses:** Added configurable First Response / Resolution SLA hours, live SLA timer badges on tickets, and one-click canned response insertion.
* **Cross-Project Escalation & Ticket Merging:** Added `POST /helpdesk/escalate/:id` (private developer task creation) and `POST /helpdesk/merge/:id`.
* **CSAT, Auto-Priority & Agent Collision:** Added `GET /helpdesk/csat/:id` rating endpoint, keyword-based priority triggers, and active-viewer collision badges.
* **Dashboards, Reports & Global Settings:** Added user-configurable Helpdesk Dashboard, Reports page, Project Menu tab, and Global Plugin Settings overview.

0.0.20
---
* Make plugin compatibility with Redmine 5.0.x

0.0.19
---
* Italian translation
* Fix logger and use new setting
* Do not send on private-notes
* Fix reopening closed issue error
* Improve de locale
* Fix typo in email_was_send_to_supportclient
* Sets To header optional
* Remove Gemfile.lock
* Find and process value of custom field directly
* Add X-Redmine-Issue-Tracker header to mailerpatch

0.0.18
---
* Remove batches as nobody has the time to fix the tests
* Remove untrue stuff from readme
* Update mail_handler_patch.rb
* Fix migration
* Incorrect issue and project ids usage
* Add space after the pre

0.0.17
---
* Fix issue by sending redmine journals with redmine_helpdesk
* Store email-details before each note by martincizek from orchitech
* Make option to reopen closed issues by email work
* Added support for reply separator by sandratatarevicova from orchitech

0.0.16
---
* Make plugin compatibility with Redmine 4.0.x
* Add option to reopen closed issues by email

0.0.15
---
* Added support for tracking email details by martincizek from orchitech

0.0.14
---
* Make plugin compatibility with Redmine 3.0.1 by Vilppu Vuorinen

0.0.13
---
* Unit and functional tests with travis and code climate support by Vilppu Vuorinen
* Add customizable email footers by martincizek
* Test compatibility with Redmine 2.6.2

0.0.12
---
* Add support for non-anonymous supportclients by martincizek
* Add issue matching based on standard MIME header references by martincizek
* Test compatibility with Redmine 2.5.3

0.0.11
---
* Make sure that the notes length is always calculated

0.0.10
---
* Fixed bug trying to send an email with empty notes

0.0.9
---
* Fixed non-working helpdesk-send-to-owner-default checkbox

0.0.8
---
* Add setting for handling send to owner default value by davidef

0.0.7
---
* Added reply-to header by barbazul

0.0.6
---
* Update code for redmine 2.4.x by Craig Gowing
* Minor compatibility issues fixed

0.0.5
---
* Fix skip validation issue 

0.0.4
---
* Update code for redmine 2.3.x
* Send any journal attachments with the email notification to the supportclient

0.0.3
---
* The sender email-address is now adjustable on a per project basis

0.0.2
---
* A standard first reply message can be send to the supportclient on ticket creation (optional, per project)
* The email-footer for the email notification to the supportclient can be adjusted (optional, per project)

0.0.1
---
* First release