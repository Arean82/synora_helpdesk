# Redmine Enterprise Helpdesk

[![Version](https://img.shields.io/badge/version-1.2.0-green.svg)](https://github.com/Arean82/synora_helpdesk)
[![Redmine](https://img.shields.io/badge/redmine-4.2_%7C_6.0%2B-blue?logo=redmine&logoColor=%23B32024&labelColor=f0f0f0)](https://www.redmine.org)
[![Ruby](https://img.shields.io/badge/ruby-3.3_%7C_4.0-red?logo=ruby&logoColor=white)](https://www.ruby-lang.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

*Maintained and developed by **Arean Narrayan** (<arean@synorastudio.in>)*

---

## Overview

**Redmine Enterprise Helpdesk (`v1.2.0`)** turns each Redmine project into an independent support queue: dedicated support address, per-project SMTP/IMAP, first-response and resolution SLA, canned responses, a signed public customer portal, an embeddable widget, inbound email via webhook or IMAP, cross-project escalation, ticket merging, CSAT, and GDPR anonymization.

State is stored in Redmine itself: tickets are ordinary issues, CSAT ratings live in the plugin's own `helpdesk_csat_ratings` table, and helpdesk configuration is held in the plugin settings hash (one `project_<id>` entry per queue).

---

## Requirements

| Requirement | Value |
| :--- | :--- |
| Redmine | CI matrix: 4.2-stable & 6.0-stable (also validated on 7.0.3) |
| Ruby / Rails | CI matrix: Ruby 3.3 (Redmine 6.0) & Ruby 4.0 (Redmine 4.2) / as shipped by Redmine |
| Database | any Redmine-supported database |
| Background jobs | ActiveJob backend (Sidekiq recommended) for `HelpdeskImapJob` and mail delivery |
| Shared cache | recommended (Redis/Memcache) for the IMAP lock and the public-form throttle; `:null_store` disables both safeguards |

**Not supported:** OAuth2 / XOAUTH2 (Microsoft 365 modern auth) and GPG/PGP encryption. The settings that used to exist for them were never implemented and have been removed; use SMTP/IMAP basic authentication (or an app password).

---

## Key Features

- **Inbound email, two ways:** a secret-protected webhook (`POST /helpdesk/inbound_email`) for Mailgun/SendGrid/Postmark/SES/Postfix, or IMAP polling through `HelpdeskImapJob`. The webhook routes by recipient address; IMAP polls each enabled project's mailbox. Both accept unknown senders as anonymous customers.
- **Per-project outbound mail:** dedicated support address, Reply-To, SMTP host/port/username/password/TLS, and a real **Test SMTP Connection** (STARTTLS or implicit TLS, authentication, 5 s timeouts, SSRF guard).
- **SLA tracking:** first-response and resolution targets per project, with global defaults. Tickets show both timers (`On Track` / `BREACHED`); dashboard and reports use the same resolver.
- **Public customer portal:** submission form, status lookup and customer replies. Both viewing and replying require a signed, expiring access token delivered in the confirmation e-mail — a ticket id alone reveals nothing.
- **Embeddable widget:** copy-paste `<script>` button; the endpoint 404s for unknown or disabled projects.
- **Automation and filtering:** configurable auto-priority keywords, sender-domain blacklist (exact or subdomain match), and attachment-extension blocking based on the actual filenames in the message.
- **Cross-project escalation and merging:** escalate creates a private developer task in another project; merge moves journals, attachments, watchers, relations and time entries, all inside a transaction.
- **CSAT:** one rating per ticket (`happy` / `neutral` / `unhappy`) stored in `helpdesk_csat_ratings`, shown in the ticket banner.
- **GDPR anonymization:** redacts e-mail addresses from the description, every journal note, and the `owner-email` / `copy-to` custom fields.
- **Reporting:** dashboard with live counts, reports with status/priority/assignee breakdowns, average first response, and CSV/JSON export.
- **Draft reply:** deterministic reply template, extensible through the `helpdesk_ai_draft` hook (no external AI service is called).
- **Permission-aware:** dashboard, reports and contacts require `view_helpdesk`; configuration requires `manage_helpdesk_settings`; ticket actions reuse Redmine's issue permissions.

---

## Installation

1. Place the plugin in `/path/to/redmine/plugins/synora_helpdesk` (folder name = plugin id).
2. Run the plugin migrations:
   ```bash
   cd /path/to/redmine
   bundle exec rake redmine:plugins:migrate RAILS_ENV=production
   ```
3. Restart Redmine.
4. Open **Administration → Plugins → Redmine Enterprise Helpdesk → Configure**.
5. Grant the permissions (see below) to the agent roles.
6. Enable the helpdesk per project under **Project → Helpdesk → Settings**, or from the plugin configuration page.

### Scheduled IMAP fetch

IMAP mail is fetched by `HelpdeskImapJob` (ActiveJob, protected by a cache lock so concurrent workers cannot import the same message twice). Schedule it from cron or systemd:

```bash
*/5 * * * * cd /path/to/redmine && bundle exec rake redmine:helpdesk:fetch_imap RAILS_ENV=production
```

The task enqueues the job and falls back to running it inline when no queue backend is available. The plugin does not start a thread inside the web process.

---

## Configuration

### Global settings

| Setting | Purpose |
| :--- | :--- |
| `default_sla_first_response` | Fallback first-response target (hours) when a project leaves it empty |
| `default_sla_resolution` | Fallback resolution target (hours) when a project leaves it empty |
| `webhook_secret` | Optional shared secret for the inbound webhook (sent as `X-Helpdesk-Secret` or `secret` parameter) |
| `smtp_host_allowlist` | Comma-separated hosts that may point at private/loopback addresses for **Test SMTP** |

Saving the global form preserves every per-project queue; only the global defaults are replaced.

### Per-project settings

| Tab | Settings |
| :--- | :--- |
| Mailbox & Routing | Enable helpdesk, support e-mail, Reply-To, SMTP host/port/username/password/TLS, IMAP host/port/username/password |
| SLA & Canned Responses | First-response and resolution SLA, canned responses (`Title \| Body`), auto-reply confirmation, auto-priority keywords, sender/domain blacklist, attachment-extension blacklist, widget snippet |

Blank password fields keep the stored secret; tick **Remove stored password** to clear it.

---

## Permissions

All permissions are granted per role and require the **Issue tracking** module on the project.

| Permission | Controls |
| :--- | :--- |
| `view_helpdesk` | Project menu entry, Dashboard, Reports, Contacts |
| `manage_helpdesk_settings` | Project settings page, saving settings, Test SMTP |
| `treat_user_as_supportclient` | Treat an issue author as an external customer (owner e-mail capture) |

Ticket actions reuse Redmine's own permissions: escalate and split require **Add issues**; merge and GDPR anonymization require **Edit issues** on every ticket involved; the draft reply requires **View issues**.

---

## Endpoints & API Reference

| Method | Endpoint | Required access | Description |
| :--- | :--- | :--- | :--- |
| `POST` | `/helpdesk/inbound_email` | webhook secret (optional) | Inbound e-mail ingestion; recipient must match a project's support address; max 10 MB |
| `POST` | `/helpdesk/escalate/:id` | `add_issues` on target | Create a private developer task in `target_project_id` and relate it to the ticket |
| `POST` | `/helpdesk/split/:id` | `add_issues` | Create a new related ticket from this one |
| `POST` | `/helpdesk/merge/:id` | `edit_issues` on both | Merge into `target_issue_id` (journals, attachments, watchers, relations, time entries) |
| `POST` | `/helpdesk/gdpr_anonymize/:id` | `edit_issues` | Redact e-mail addresses from description, notes and customer custom fields |
| `POST` | `/helpdesk/ai_draft/:id` | `view_issues` | Return a draft reply (JSON) |
| `GET` | `/helpdesk/public/:project_id` | public | Anonymous ticket form (404 when helpdesk is disabled) |
| `POST` | `/helpdesk/public/:project_id` | public | Submit a ticket (validated address, blacklist, 5 per 10 min per IP) |
| `GET` | `/helpdesk/status?ticket_id=&token=` | public + signed token | Ticket status |
| `POST` | `/helpdesk/status/reply` | public + signed token | Customer reply |
| `GET` | `/helpdesk/csat/:id?rating=happy` | public | Record a CSAT rating |
| `GET` | `/helpdesk/widget/:project_id.js` | public | Widget script (404 when disabled/unknown) |
| `GET` | `/projects/:project_id/helpdesk/settings` | `manage_helpdesk_settings` | Settings page |
| `POST` | `/projects/:project_id/helpdesk/settings` | `manage_helpdesk_settings` | Save settings |
| `POST` | `/projects/:project_id/helpdesk/test_smtp` | `manage_helpdesk_settings` | Test the SMTP connection |
| `GET` | `/projects/:project_id/helpdesk/dashboard` | `view_helpdesk` | Queue dashboard |
| `GET` | `/projects/:project_id/helpdesk/reports` | `view_helpdesk` | Reports (`.html`, `.json`, `.csv`) |
| `GET` | `/projects/:project_id/helpdesk/contacts` | `view_helpdesk` | Customer contacts directory |

### Inbound webhook example

```bash
curl -X POST "https://redmine.example.com/helpdesk/inbound_email" \
  -H "X-Helpdesk-Secret: $WEBHOOK_SECRET" \
  -F "recipient=support@client-a.com" \
  -F "sender=customer@example.org" \
  --data-urlencode "raw_email@message.eml"
```

Unrouted recipients are rejected with `422` — the webhook never falls back to a body `project:` keyword, so a sender cannot redirect mail into another queue.

---

## Security notes

- **Public portal:** status and reply require a signed token (Rails `message_verifier`, 90-day expiry). Ticket ids are not enumerable.
- **Webhook:** constant-time secret comparison, 10 MB cap, generic error responses (details go to the log), and no project override from the message body.
- **Public form:** requires the project helpdesk to be enabled, validates the address, applies the blacklist, throttles per IP, and uses a fixed acknowledgement subject.
- **Test SMTP:** refuses hosts resolving to loopback/private/link-local/reserved ranges unless allowlisted.
- **Credentials:** SMTP/IMAP passwords are never echoed to the browser; they are AES-encrypted with Redmine's cipher when `database_cipher_key` is configured in `config/configuration.yml`.

---

## Upgrading from 1.0.0

1. Replace the plugin directory and run `bundle exec rake redmine:plugins:migrate RAILS_ENV=production`.
   Migrations `011` (custom-value backfill) and `012` (CSAT table, legacy `csat_*` cleanup) are new.
2. Grant `view_helpdesk` / `manage_helpdesk_settings` to agent roles — dashboard, reports, contacts and settings now enforce them.
3. Public portal links now require the signed `token`; old `?ticket_id=N` links no longer work. Customers get the link in the confirmation e-mail; agents can copy it from the ticket.
4. The inbound webhook must be called with a recipient that matches a project support address.
5. IMAP is fetched by the scheduled job; add the cron entry above.
6. OAuth2/XOAUTH2 and GPG/PGP settings were removed (they were never implemented).
7. These rake tasks were removed: `helpdesk:localdb:*`, `helpdesk:ci`, `helpdesk:prepare_local`, `helpdesk:install`, `helpdesk:test` (use Redmine's `redmine:plugins:test`).

---

## Testing

```bash
cd /path/to/redmine
bundle exec rake redmine:plugins:test NAME=synora_helpdesk RAILS_ENV=test
```

Unit tests cover the e-mail redactor, reply separator, host validator, public tokens, SLA resolution, CSAT model, journal patch, mail handler patch, mailer, macro expander and plugin registration; a functional test covers the send-to-owner bridge.

---

## Documentation & License
- See [USER_MANUAL.md](USER_MANUAL.md) for a step-by-step guide.
- Distributed under the **MIT License**. See [LICENSE](LICENSE).
