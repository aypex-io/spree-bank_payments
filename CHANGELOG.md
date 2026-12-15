# Changelog

All notable changes to this project are documented in this file.

## 6.1.3

Spree 6.1 support.

### Fixed

- **On Spree 6.1 a transfer can be applied again.** Spree 6.1's capture
  workflow refuses a capture when the gateway's `can_capture?` is false. The
  gateway answered false always, to keep the dashboard's Capture action
  hidden, so every transfer, auto-applied or applied by staff, was refused
  with `payment_not_capturable` and no bank transfer order could be paid.
  `can_capture?` is now true only inside the capture `ApplyTransfer` runs
  (`Spree::BankPayments::Current.applying_transfer`). Staff still see no
  Capture action, and `GuardCapture` still refuses any other capture.
- **On Spree 6.1 a blocked completion no longer "returns" an unpaid bank
  transfer.** When a cart fails to complete for a reason no retry changes (a
  lapsed coupon, a failed validation), Spree 6.1 returns the payment of every
  session holding money on it: it voids the payment, cancels the session,
  reports a `PaymentReturned` error and answers 422 `payment_returned`. It
  counted a completed bank transfer session whose payment is pending, though
  no money had moved, so the buyer was told their payment was returned and
  lost the session. `Spree::BankPayments::UnpaidSessionsHoldNoMoney`,
  prepended onto `Spree::Cart` where Spree defines
  `payment_sessions_holding_money` (6.1 on), leaves unpaid bank transfer
  sessions out of it, as `CartFence` leaves them out of the cart fence: the
  buyer gets the failure itself and can complete with the same session once
  the cart is fixed, as on 6.0.7.

### Changed

- `CartFence`'s copy of `payment_session_settled?` is checked against Spree
  6.1.0, which leaves it unchanged.
- CI also runs Spree 6.0.7, the first release with the cart fence.

The dashboard plugin is unchanged; it moves to 6.1.3 with the gem.

## 6.1.2

### Fixed

- **Spree 6.0.7 no longer locks a cart whose buyer chose bank transfer but
  whose order was not placed.** From 6.0.7 Spree fences a cart once a payment
  session on it is processing or completed: the Store API answers its cart
  writes with 409 `completion_in_progress`, so the gateway webhook can still
  place the order for the money taken. A bank transfer session is processing
  as soon as the buyer completes it, but no money moves until a transfer is
  applied to the placed order. So when placing the order then failed (a line
  out of stock, a coupon lapsed), the buyer could not change the cart, choose
  bank transfer again or choose another method. Choosing another method also
  left the bank transfer payment pending and its discount on the cart, because
  `ReleaseSelection` refuses to release a claimed cart.

  `Spree::BankPayments::CartFence`, prepended onto `Spree::Cart` where Spree
  defines `payment_session_settled?`, decides the fence as Spree does over the
  cart's sessions, leaving out bank transfer sessions that no completed payment
  settled. Every other gateway's session fences the cart as before, and so
  does a bank transfer session whose payment is completed. A completion
  attempt still claims the cart. Spree 6.0.0 to 6.0.6 are unaffected.

  `CartFence` repeats the body of Spree's method; a spec fails on each new
  Spree release until the copy has been checked against it.

The dashboard plugin is unchanged; it moves to 6.1.2 with the gem.

## 6.1.1

A dashboard plugin release. The gem's Ruby code is unchanged; it moves to
6.1.1 because the gem and the plugin share a version.

### Changed

- **The plugin accepts i18next 27 and react-i18next 18** as well as 26 and 17
  (`i18next ^26.2.0 || ^27.0.0`, `react-i18next ^17.0.8 || ^18.0.0`). Spree
  6.0.4's dashboard accepts both, and the dashboard template of `@spree/cli`
  3.7.0 starts new stores on 27 and 18, which 6.1.0's peer ranges refused. The
  plugin's strings, its use of `useTranslation` and the bundle it registers
  work unchanged on both.

### Fixed

- **A host dashboard's `tsc` passes with the plugin installed.** Leaving the
  record-transfer page or a transfer's page for the queue failed type checking
  in the host (`Property 'search' is missing`): the queue route's search
  validator was a plain function, so TanStack Router required the queue's
  whole search state on every link to it. The validator marks its input with
  `SearchSchemaInput`, so a link may pass any search or none. Nothing changes
  at runtime: a visit with no search still opens on unmatched transfers.

## 6.1.0

Found running the gem and its dashboard plugin end to end on a stock Spree 6
store, which sends the gem's own emails and schedules jobs with Solid Queue.
6.0.1 was never released; its fixes ship here.

### Added

- **An email when an unpaid order is cancelled.** The bundled mailer now sends
  one on `bank_transfer.expired`: the order, the amount, the deadline that
  passed, and what to do if the transfer was already sent. A store on the
  mailer previously told the buyer nothing, because expiry cancels with
  `notify_customer: false`.
- **The install generator schedules the jobs.** It writes `ExpireSessionsJob`,
  `SendRemindersJob` and `PollJob` into `config/recurring.yml` (Solid Queue,
  a stock Spree 6 store) or `config/schedule.yml` (sidekiq-cron), chosen from
  the app's Active Job adapter or `--scheduler`. On an existing install, run
  `bin/rails g spree:bank_payments:install --skip-migrations` to schedule
  the jobs only; it schedules nothing twice. A schedule file it cannot edit
  safely (an anchored or aliased `production` key, ERB, no environment keys)
  is left as it is, and the jobs are listed to add by hand.

### Changed

- **The instructions and reminder emails name the order and give the
  deadline.** Subjects are "Bank transfer details for order #R123" and
  "Reminder: pay for order #R123 by 11 November 2026", after the store's
  name, as Spree's own emails start. The body gives the deadline as a date
  and time in the store's time zone, and the reminder no longer counts days
  ("within 1 days"). Every email has a plain-text part.
- The bundled mailer honours the store's "send customer emails" setting
  (`send_consumer_transactional_emails`), as Spree's own customer emails do.
- The `spree.bank_payments.pay_within` translation is gone; the email copy is
  under `spree.bank_payments.mailer`.
- The dashboard plugin has unit tests (`pnpm test`), run in CI and before
  each npm release.

### Fixed

- **The dashboard queue ignored every filter and the search.** The plugin
  sent the table's filters as bare query parameters (`state_in=unmatched`),
  and Spree's Admin API reads filters only from `q[...]`, so the queue listed
  every transfer whatever the status chip, search or date range said. They
  are now sent as `q[...]`, as Spree's own resource clients send them.
- **Clearing the queue's filters brought the "unmatched" default back.**
  "Clear all", or "Select all" in the status chip, now lists every transfer.
  Only a fresh visit, from the sidebar, opens on unmatched transfers.
- **A recorded transfer's date is read in the store's time zone.** The record
  form sends the day the money arrived, and the server read it as midnight
  UTC, so the queue showed a transfer received today as "about 23 hours ago"
  and a store west of UTC could show the day before. The form also defaulted
  to the browser's UTC date, a day ahead every evening west of UTC. Transfers
  already recorded keep their identity, so recording one again still says
  "already recorded". Their stored time is not changed: in a store west of
  UTC, one recorded on 6.0.x still shows the day before.
- The queue and the transfer page show the day a transfer arrived as a date
  in the store's time zone, not a relative time.

## 6.0.0

Spree 6 support. The major version tracks Spree's, so 6.x supports Spree 6.
Spree 5.6 stays on 5.3.x, on the `5-3-stable` branch. To upgrade, see
[docs/upgrading-5-to-6.md](docs/upgrading-5-to-6.md).

### Requirements

- Spree `~> 6.0` and Ruby 3.3 or newer. The 5.x releases do not install on
  Spree 6.
- The `spree_admin` dependency is gone: Spree 6 has no Rails admin.

### Removed

- **The Rails admin screens**: the unmatched-transfers queue, the "record a
  received transfer" form, the bank accounts screen, the sidebar entry, the
  order panel partial and the payment method configuration guide. Spree 6's
  dashboard plugin replaces them (see "The dashboard" below).
- **The Rails storefront partials** (the checkout payment partial and
  `spree/bank_payments/_order_instructions`). A storefront reads the quote
  from the Store API instead.
- `Gateway#bank_details` (deprecated in 5.2.0), `#method_type`,
  `#description_partial_name`, `#configuration_guide_partial_name` and
  `#auto_capture?`.
- `Spree::BankPayments.gateway_type_names` and `.gateway_scope`.

### The dashboard

- **A Spree dashboard plugin**, `@aypex-io/spree-bank-payments-dashboard` on
  npm, released with the gem at the same version. `pnpm add` it in the
  dashboard app and the next build picks it up. It brings back the 5.x
  screens: the unmatched-transfers queue under Orders, each transfer's
  possible matches with Apply and Ignore, recording a received transfer, the
  bank accounts screen, a Bank transfer card on the order page and the
  payment method's setup guide.
- **Applying a transfer for a different amount asks first.** The Admin API
  answers 422 `amount_mismatch`, with both amounts, until the request
  confirms with `confirm_mismatch`.
- **Accounts can be added by hand** from the dashboard, for the `manual`
  reconciler. Sync from provider is offered only for a provider's
  reconciler, as in 5.x.
- **An Admin API** under `/api/v3/admin/bank_payments`: transfers (list,
  show, suggestions, record, apply, ignore), the store's bank transfer
  payment methods, each one's accounts (list, create, update, delete, sync
  plan, sync) and reconciler health, and an order's bank transfer. Transfers and accounts have prefixed ids,
  `btxfr_` and `bacct_`.
- **A Bank transfers permission** for staff roles (`read_bank_payments`,
  `write_bank_payments`): read to see the queue, write to act on it.

### Checkout

- **The gateway is session-based** and its API type is `bank_transfer`.
  Creating a payment session quotes the cart: a fresh reference, the amount
  due after the discount, the deadline and the bank details, under
  `external_data.bank_transfer`, which a client cannot write. Completing the
  session re-quotes, then leaves a pending payment carrying the reference, so
  Spree places the order unpaid (`payment_status` `authorized`).
- **Changing the cart after choosing bank transfer** re-quotes it, up to the
  moment the order is placed: completing the session re-quotes, and so does
  completing the cart, under Spree's lock. The quote, the pending payment and
  the order total are always equal.
- **A released, expired or completed session cannot be completed again**
  (or updated): the Store API answers 422, so an order is never placed
  against a reference nothing will match.
- **Switching to another payment method releases bank transfer first.**
  Before the Store API creates another method's session or payment, or
  updates or completes one created earlier, the bank transfer session is
  cancelled, its payment voided and the discount recalculated away, so the
  other method charges the full total. A request Spree refuses releases
  nothing. A bank transfer session the buyer never completed is released when
  the cart completes, so an order is never placed on a discount bank transfer
  is not paying.
- **Spree holds dispatch of an unpaid bank transfer order** unless staff
  force it: the gateway captures at checkout, so its pending payment does not
  count as money staff have taken charge of collecting. `authorize` and
  `purchase` refuse, and the dashboard offers no Capture: Spree's capture
  workflow refuses a bank transfer payment unless a transfer is being applied
  to it. Money moves only when a transfer is reconciled.
- **The Store API shows the quote**: a bank transfer payment, on the cart and
  on the order, carries a `bank_transfer` field with the reference, amount,
  deadline and bank details. The payment method carries
  `bank_transfer.discount_percent` and `expiry_days`.

### Discount

- Written as one `manual` `Spree::Discount` per line item, found by
  `metadata.source = "spree_bank_payments"`, through an adjuster registered in
  `Spree.adjusters`. The figures do not change: 3% off a 20% VAT-inclusive
  100.00 line records 16.17 VAT, and a 20% promotion plus 3% is 23%. Shares
  round to the currency's own minor unit.

### Reconciliation and expiry

- A transfer settles through `Spree.payment_capture_workflow`, so Spree
  records the capture and publishes `payment.captured`. Under the order's
  lock it re-checks that the session is still open and the order still
  placed, so a second transfer racing the first queues rather than being
  marked applied with nothing captured.
- **Only placed orders reconcile automatically.** A transfer quoting a
  reference from a checkout that was never placed queues for a person, and is
  never suggested; it is not used to place the cart.
- `parse_webhook_event` ingests the transfer and returns `nil`, so Spree's
  webhook workflow has nothing to settle a second time.
- An unpaid placed order past its deadline is cancelled through
  `Spree.order_cancel_workflow`, which releases its stock and voids the
  payment, with a staff note. A cancel Spree refuses, or one that raises,
  leaves the session open and reports `bank_transfer.expiry_failed`, and the
  run carries on with the next session. A session whose checkout was never
  placed is expired silently.
- An order counts as paid when its `payment_status` is `paid`, `overcharged`,
  `partially_refunded` or `refunded`: it is never cancelled for an unpaid
  transfer, and a transfer for it queues for a person.
- **Upgrading:** Spree's own upgrade writes each 5.x bank transfer discount as
  a 0.00 surcharge. Run `bin/rails spree_bank_payments:upgrade:legacy_discounts`
  after `spree:upgrade` to restore them as discounts; otherwise the next
  re-sum of such an order raises its total by the discount.

### Events and email

- **Instructions are sent when the order is placed**, not when the session is
  created, and the payment window starts then. Reminders go only to placed
  orders.
- Every event is declared. The operational ones
  (`reconciler_unhealthy`, `expiry_failed`, `reconciler_health.*`) are
  declared `webhook: false`: their payloads carry error text.
- Events are published under the gateway's store, so they reach webhook
  endpoints from the background jobs too.
- **Payloads use string keys and prefixed ids** (`ps_...`, `pm_...`), and the
  customer-facing payload adds `order_id`, `discount_percent` and
  `bank_details`. A subscriber reading `payload[:payment_session_id]` must
  read `payload['payment_session_id']`.
- The default mailer is `Spree::BankPayments::InstructionsMailerSubscriber`,
  registered through `Spree.subscribers`. 5.x subscribed blocks from
  `to_prepare`, which on Spree 6 stopped every one of Spree's own subscribers
  from registering. `InstructionsMailer` takes the session's prefixed id.

## 5.3.0

### Upgrading from 5.2.0

Adds columns, so this is not gem-bump-only:

```sh
bin/rails spree_bank_payments:install:migrations
bin/rails db:migrate
```

**Run the migration before or with the deploy, never after.** `Gateway#health`
reads `reconciler_state.health_status`, and it is now on the checkout path.
In a rolling deploy, any pod running 5.3.0 against the 5.2.0 schema raises
`NoMethodError` on `health_status` for every non-Manual gateway — a checkout
500 for the whole window between the code going out and the migration landing.
The columns are additive and nullable, so 5.2.0 pods are perfectly happy
against the 5.3.0 schema; migrate first and the window does not exist.

**A revoked consent means unpaid orders stop expiring.** `ExpireSessionsJob`
gates on `reconciler_healthy?` and refuses to cancel while it cannot see the
bank, which is correct — cancelling orders customers have already paid for is
the worse failure. But `:consent_revoked` is by definition a state that never
resolves on its own, so from the moment it is reported, unpaid orders and the
stock they reserve accumulate until a human re-authorises the provider. Alert
on `reason="consent_revoked"` and treat it as a page, not a ticket.

### Added

**Three-state reconciler health.** `Reconcilers::Base#health` returns `:ok`,
`:transient` or `:consent_revoked`. A boolean could not separate a retryable
provider outage from a dead authorisation, and the two need different responses:
`:transient` keeps offering at checkout, because those transfers still arrive
and reconcile once the provider returns, while `:consent_revoked` withdraws the
payment method, because nothing will ever reconcile against it.

**Backward compatible.** A reconciler written against 5.1.1 or 5.2.0, overriding
only `#healthy?`, works unmodified — `#health` derives from it. A reconciler
overriding only `#health` gets `#healthy?` derived in turn.

**Health transition logging, owned by core.** Logged on transition and at most
hourly thereafter, with a stable `event=` key so alert rules never depend on
prose. `:transient` logs WARN, `:consent_revoked` logs ERROR, recovery logs INFO.
`bank_transfer.reconciler_health.unhealthy` and
`bank_transfer.reconciler_health.recovered` are also published through
`Spree::Events`. They sit under the same `bank_transfer.` prefix as every other
event this gem publishes, so `Spree::Events.subscribe('bank_transfer.*', …)` —
the pattern the README documents — receives them.

Note these are distinct from the flat `bank_transfer.reconciler_unhealthy`
published by `ExpireSessionsJob`, which is unchanged: that one says the expiry
job declined to cancel anything, this pair reports the reconciler's own health.

The `reason` is drawn from a closed enum — `ok`, `provider_error`,
`consent_revoked`, `unknown` — and unrecognised values collapse to `unknown`.
It is never built from an exception message or a response body. The enum is
deliberately only what core can actually emit: widening it later is
non-breaking, narrowing it is not.

**`pooled` on bank accounts.** Carried from `AccountData` through `SyncAccounts`.
A pooled account shares its coordinates with other customers of the provider, so
the payment reference is the only thing separating two payers. Auto-apply has
always required an exact reference match; `spec/services/spree/bank_payments/pooled_account_matching_spec.rb`
now locks that invariant explicitly.

## 5.2.0

### Upgrading from 5.1.1

This release adds tables and columns, so the upgrade is not gem-bump-only.
From the host app, after bumping the gem:

```sh
bin/rails spree_bank_payments:install:migrations
bin/rails db:migrate
```

`db:migrate` runs the legacy preference migration described under
"Legacy preference migration" below, which folds your existing `account_*`
preferences into a `BankAccount` so the store keeps quoting exactly what it
quoted before. Then read the BREAKING CHANGE below: any host code calling
`Gateway#bank_details` needs a change.

### BREAKING CHANGE

**`Gateway#bank_details` now returns `Array<Spree::BankPayments::DetailSet>`,
not a `Hash`.** The method was kept — nothing was renamed or removed — but a
host reading it as a `Hash` will get a `TypeError`, not a missing-method
error, the moment it upgrades:

```ruby
# 5.1.1
gateway.bank_details[:iban]      #=> "GB00REVO00000000000000"

# 5.2.0
gateway.bank_details[:iban]      #=> TypeError: no implicit conversion of Symbol into Integer
gateway.bank_details[0].fields   #=> [["IBAN", "GB00REVO00000000000000"], ["BIC", "REVOGB21"]]
```

Two alternatives were considered and rejected:

- **Back-mapping the first detail set onto the old five keys** (`:name`,
  `:iban`, `:bic`, `:sort_code`, `:number`). Rejected: detail-set labels are
  arbitrary per country (a US account has a routing number, not a sort
  code), so there is no general mapping back onto five fixed keys. A
  silently wrong `Hash` — one that quietly drops or mislabels fields — is
  worse than a loud `TypeError` a host discovers in CI.
- **Bumping to 6.0.0 instead of 5.2.0.** Rejected: this gem's major version
  tracks Spree's major version (`spree-bank_payments` 5.x supports Spree
  5.x). A 6.0.0 release would falsely advertise Spree 6 support that
  doesn't exist.

**Fix:** call `bank_details_for(currency)` instead, and iterate the returned
detail sets:

```ruby
gateway.bank_details_for(order.currency).each do |detail_set|
  detail_set.label   #=> "UK payments"
  detail_set.fields   #=> [["Sort code", "04-00-75"], ["Account number", "12345678"]]
end
```

`#bank_details` itself is unchanged in one respect: it still quotes the
*offered* account for the store's default currency (`Spree::Config[:currency]`),
via `bank_details_for`, and still emits a one-time deprecation warning. Only
its return type changed, to keep it truthful about what an account now is:
a store can hold more than one detail set (local + international) per
currency, and a `Hash` had no way to represent that.

### Added

**Multi-currency bank accounts.** A store can now configure one bank
account per currency (`Spree::BankPayments::BankAccount`), instead of a
single flat set of `account_*` preferences shared by every currency. See
the README's "Bank accounts and currencies" section for the full model —
briefly:

- Customers are always shown every detail set on the offered account for
  their order's currency (local and international both) — never inferred
  from billing country.
- The admin checklist allows at most one *offered* account per currency,
  enforced by a partial unique database index — not just a form validation.
- Every synced account is watched (polled/webhooked) regardless of whether
  it is offered, so switching which account is offered for a currency never
  strands a transfer already in flight against the old one.
- A currency with no offered account is not presented at checkout for that
  currency (`available_for_order?` returns `false`), unless the order
  already holds an open same-currency session against this gateway.
- Accounts can be synced from a provider (`Reconciler#sync_accounts`) or
  entered by hand in the admin. Sync never sets `offered` and never rewrites
  `bank_account_id` on an existing session — both are left to a human and to
  history respectively.
- A soft-deleted account is not silently resurrected by a later sync; it is
  reported as skipped in the sync diff instead.

**Legacy preference migration.** A data migration
(`db/migrate/20260817000004_migrate_legacy_account_preferences.rb`) folds
any existing `account_*` preferences into one `BankAccount`, marked
`offered`, for the store's default currency. An upgrading install keeps
quoting exactly what it quoted before — no manual step required.

### Reconciler contract additions

All additions are backward compatible with the contract published in 5.1.1.
**A reconciler gem built against 5.1.1 keeps working unmodified against
5.2.0** — nothing already implemented changed shape, and everything new is
either optional to override or defaults to `[]`/`nil`.

- **`sync_accounts` → `Array<Spree::BankPayments::AccountData>`.** New,
  optional override point on `Reconcilers::Base`; the default and `Manual`
  both return `[]`. `AccountData` carries `provider_account_id`, `currency`,
  and `details` in the normalised detail-set shape (the same shape
  `BankAccount#details` stores).
- **`TransferData` gains `provider_account_id`**, defaulting to `nil`. The
  initializer is keyword-only, so this is additive: existing construction
  calls are unaffected.
- **`poll(since:)` is unchanged.** Per-account fetching stays the
  provider's business.
- The exported shared example groups gain a third group,
  `'a bank transfer reconciler that returns accounts'` — provider authors
  must run it alongside the existing two (`'a bank transfer reconciler'` and
  `'a bank transfer reconciler that returns transfers'`) if their reconciler
  implements `sync_accounts`. It exists because the base group cannot check
  element types against an empty result.

## 5.1.1

### Fixed

- The admin order panel badged a **superseded** bank-transfer session as
  "Expired". A session is superseded (canceled) when the order was settled by
  another payment method, and its `expires_at` is usually already in the past —
  so testing the time-based `expired?` predicate first labelled a card-paid
  order as expired. The badge now branches on session **status**, and shows
  "Superseded" for that case.

  The same change fixes a second misreport: a *pending* session past its expiry
  that the sweeper has not reached yet is still matched by `.open`, so a
  transfer can still be auto-applied to it. It now correctly reads "Awaiting
  transfer" rather than "Expired".

### Documentation

- The manual "record a received transfer" form derives a transfer's identity
  from the values entered, which makes resubmission safe but also means two
  genuinely separate transfers matching on every recorded field are treated as
  one. The README said only the first half; it now says both, with guidance for
  recording a real duplicate payment.

## 5.1.0

**The bank-transfer discount is now tax-aware.**

`discount_percent` was applied as a single order-level `Spree::Adjustment`.
Order-level adjustments never reach Spree's `taxable_adjustment_total`, so on a
tax-inclusive (VAT) store the customer paid less while the order still recorded
tax on the undiscounted price. This was documented as a known limitation; it is
now fixed.

The discount is applied as one adjustment **per line item**, allocated
proportionally to each line's amount with largest-remainder rounding so the
parts sum to exactly `-(item_total * pct / 100)` — naive per-line rounding
drifts by a cent, and `order.total` must match the amount quoted on the payment
session or auto-apply's exact-equality check sends every payment to the manual
queue. A new `Spree::BankPayments::Adjuster::Discount`, registered in
`config.spree.adjusters`, folds these into `taxable_adjustment_total` before tax
is computed, so recorded tax now falls with the discount. (It is inserted ahead
of `Spree::Adjustable::Adjuster::Tax` so the array reads in execution order, but
Spree runs the tax adjuster last by construction — the position is cosmetic.)

The type filters match subclassed gateways, consistently with `is_a?`-based
detection: a store subclassing `Spree::BankPayments::Gateway` gets the same tax
treatment and the same cleanup on a payment-method switch.

The discount **stacks with promotions** — it is not a competing promo
adjustment, so neither side is marked ineligible. A 20% promotion plus a 3%
transfer discount is 23% off. Set `discount_percent` accordingly.

`remove_existing` now searches every adjustment carrying the order's id rather
than only order-adjustable ones, so a payment-method switch cannot orphan the
line-item adjustments (and still cleans up adjustments written by 5.0.x).

Minor, not patch: this changes recorded tax on existing tax-inclusive stores.

## 5.0.0

First public release on RubyGems, as `spree-bank_payments`.

This gem was developed under the working names `aypex_bank_transfer`,
`spree_bank_transfer` and `spree_bank_payments`, but was never published under any
of them.

Every spelling of `bank_transfer` turned out to be unavailable. Two different
owners hold the underscore and hyphen forms — `spree_bank_transfer` (vinsol, 2013)
and `spree-bank-transfer` (Mohit Bansal, 2014) — and `spree-bank_transfer` is
rejected too, because RubyGems refuses a new name that is too similar to an
existing one and treats `-` and `_` as equivalent. An API 404 on a gem name means
"no exact match", not "publishable".

`spree-bank_payments` is free, and the spelling is correct on its own terms: a dash
denotes a gem under another gem's namespace while an underscore joins words within
one level, so the gem name, the require path (`spree/bank_payments`) and the Ruby
namespace (`Spree::BankPayments`) all agree.

The *domain* vocabulary is still "bank transfer" — that is what the payment
instrument is. Only the gem namespace is `BankPayments`.

**Versioning:** the major version tracks Spree's major version — `spree-bank_payments`
5.x supports Spree 5.x. The gemspec requires `spree >= 5.6.0`.

If you tracked this repository from git before 5.0.0, note:

- **Gem name** is `spree-bank_payments`. `gem 'spree-bank_payments'` is all a host
  app needs — `Bundler.require` resolves through a shim at `lib/spree-bank_payments.rb`.
- **Require path** is now `spree/bank_payments`.
- **Ruby namespace** is now `Spree::BankPayments` (was the top-level `SpreeBankPayments`).
  Note the nesting change: these constants now live under `Spree`.
- **Install generator** is now `rails g spree:bank_payments:install`.
- **Database tables** are `spree_bank_payments_incoming_transfers` and
  `spree_bank_payments_reconciler_states`. The migrations were edited in place
  rather than shipped as renames, which is safe only because no host application
  had ever run them. There is no upgrade path from an earlier checkout that had
  already migrated — drop the old tables and re-run.
- **Unchanged:** `Spree::PaymentSessions::BankTransfer`,
  `Spree::Admin::BankTransfersController`, `IncomingTransfer`, `TransferData`, and
  the admin routes.

`engine_name` is `spree_bank_payments`: it generates route helper prefixes and the
`spree_bank_payments:install:migrations` rake task, so it must be a valid Ruby
identifier and cannot take a dash.

### Features

- Bank transfer payment method with a configurable checkout discount, expiry
  window, and unique per-order payment references.
- Pluggable reconciliation of incoming transfers, with a manual reconciler that
  works out of the box and a documented interface for bank-specific backends.
- Admin queue for transfers that cannot be matched automatically, with match
  suggestions backed by `pg_trgm` similarity.
- Instruction and reminder mailers, session expiry, and polling jobs.
- PostgreSQL only: `jsonb`, partial unique indexes and `pg_trgm` are load-bearing.
