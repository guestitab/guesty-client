# Changelog

## [Unreleased]

## [0.2.7] - 2027-01-02

### Fixed

- Preserve overall Airbnb, Booking.com and Vrbo review ratings even when category scores are missing. Keep unrated reviews distinct from zero-star reviews.
- `Guesty::Reservations::Reviews::Index` keeps the review ID, reservation ID and timestamp for entries without review content so callers can paginate by the number of returned entries.
- `Guesty::ApiError#permanent_rejection?` returns `false` for known transient Guesty glitches (`guesty_glitch?`) and propagation responses (`reservation_not_ready?`) that arrive with 4xx statuses, so `Guesty.unapplied?` and `Guesty.delivery_unknown?` treat them as unknown/retryable instead of permanent rejections.

## [0.2.6] - 2026-12-20

### Fixed

- `Guesty::Guests::Profiles::Update#prepare_tags` defaults `current_profile[:tags]` to `[]` when Guesty omits `tags` on a guest profile, avoiding `NoMethodError: undefined method '-' for true` (`NilClass#|`).

## [0.2.5] - 2026-12-19

### Added

- `Guesty::ApiError#transient_quote_error?` classifies Guesty's transient quote errors (`No valid quotes returned for this inquiry`, `[calculateMoney] Did not find suitable FIN quote`) at the gem boundary.
- `Guesty::Homes::Calendars::Update` updates a listing's calendar availability via `PUT /availability-pricing/api/calendar/listings/{home_id}` (`available` or `unavailable`, with an optional `note:`).

## [0.2.4] - 2026-12-11

### Added

- `Guesty::ApiError#reservation_not_ready?` classifies Guesty's reservation propagation errors (`Reservation not found`, `PAYMENT_RESERVATION_NOT_READY`) at the gem boundary.
- `Guesty::Conversations.normalize_attachment_url` (used by `Conversations::Posts::Index` and `Conversations::Attachments::Index`) upgrades insecure `http://guesty.s3.amazonaws.com/...` attachment URLs to `https://`.

## [0.2.3] - 2026-11-22

### Fixed

- `AccessTokens::Upsert` can no longer take a priority offline when Guesty's token endpoint fails. Guesty counts every
  token request, 502 answers included, against 5 per day per client id and answers 429 until 00:00 UTC. Minting is now
  throttled per slot through `Guesty.config.rate_limiter` (`guesty_token_mint_<slot>`, once per 10 minutes, a throttled
  caller raises `ThrottledError` without a request); a token expiring within 30 minutes is refreshed ahead and kept
  when the mint fails; a slot with no valid token borrows another slot's valid token (never saved under the dead slot,
  which keeps minting for itself) and raises the original error only when no slot has one.

## [0.2.2] - 2026-11-19

### Added

- `Reservations::Resolutions::Index` reads `GET /airbnb-resolutions-center/reservations/{id}/resolutions`, the
  reservation's closed Airbnb Resolution Center requests created in the `created_at:` Range (both ends required).
  Each comes back as `{ external_id:, state:, amount_paid:, currency:, closed_at: }`: `external_id` is Airbnb's
  request id (as in `airbnb.com/resolutions/<id>`), `state` the lowercased status (`CLOSED_STATE`) and `closed_at`
  Airbnb's last update.

## [0.2.1] - 2026-11-18

### Added

- `Conversations::Posts::Index` keeps the posts Guesty marks `sentBy: channel`: emails the booking channel itself
  sends, such as Airbnb Resolution Center notices. They come back with `sender_kind: "channel"` and the email's text
  (`plainTextBody`) as `body`; `CHANNEL_SENDER` names the value.

## [0.2.0] - 2026-11-10

Migrates the reservation surface off the legacy `/reservations` resources, which Guesty retires on
2027-03-01 (<https://open-api-docs.guesty.com/docs/reservation-migration>), and moves the pieces that spoke
Guestit's own vocabulary back into the host.

### Breaking

- `Reservations::Search` now reads `GET /reservations-v3/search`: the `fields:` keyword is gone (the payload
  is fixed and lean, keyed by `reservationId`; guest, money and conversationId are not embedded) and the
  result is `{ results:, pagination: }` with `pagination.hasMore` instead of `count`. Filters are
  `status`, `confirmation_code`, `listing_id`, `source` (one value or an Array) and `check_in`, `check_out`,
  `created_at` (a Ruby Range); `ids`, `updated_at` and `conversation_id` have no v3 equivalent.
- `Reservations::Show` now reads `GET /reservations-v3`: the `fields:` keyword is gone, and an unknown id
  fails with a fatal `Guesty::Error` instead of a 404 `Guesty::ApiError`. The v3 reservation embeds no
  `money`: read `hostPayout`, `totalPaid` and `currency` from `Payments::Index`.
- `Reservations::Update` and `Reservations::Stays::Update` are removed. The broad `PUT /reservations/{id}`
  is replaced by one endpoint per operation: `Status::Update`/`Status::Cancel`, `Dates::Update`,
  `CustomFields::Update` (all unchanged) plus the new `Guests::Update`, `ConfirmationCode::Update`,
  `Source::Update`, `BookingDate::Update` and `Relocate`.
- `Reservations::AccommodationFare::Update` reads the current fare from `GuestFolio::InvoiceItems::Index`
  instead of the legacy reservation's `money.invoiceItems`.
- Host vocabulary moves out of the gem, into the host:
  - `Reservations::Payments::Create` is removed. It was Guestit's idempotent record of a Stripe payment;
    compose `Payments::Index` and `Payments::Record` instead.
  - `Reservations::Flags::Update` and `config.custom_fields` are removed. Pass the account's field ids to
    `Reservations::CustomFields::Update`.
  - `config.sync_guest_and_reservation_changes` and `Guesty.sync_guest_and_reservation_changes?` are
    removed. The gem never read the flag.
  - `Conversations::Messages::Reply::BOOKING_MODULE_TYPES` and `.module_type_for` are removed. They mapped
    the host's channel names to Guesty module types.
- `Guesty::MemoryTokenStore#clear` is removed.

### Changed

- Every operation reads its response through one private `Operation#request`, which returns the parsed body
  and raises the `ApiError` that `#call` turns into the `Failure`. The failures are the same, with one
  exception: `Conversations::Index` now fails with the `Guesty::ApiError` itself instead of re-wrapping its
  message in a plain `Guesty::Error`.
- `Reservations::Show` reads through `Reservations::Index`.
- `Conversations.summary(conversation)` builds the `{ id:, reservations: }` hash that `Conversations::Index`,
  `Search` and `Show` return.

### Added

- `Reservations::Index`: up to 10 reservations by id from `GET /reservations-v3`.
- `Reservations::Guests::Update`: `PUT /reservations-v3/{id}/guests` (guestsCount + numberOfGuests).
- `Reservations::ConfirmationCode::Update`: `PUT /reservations-v3/{id}/confirmation-code`.
- `Reservations::Source::Update`: `PUT /reservations-v3/{id}/source`.
- `Reservations::BookingDate::Update`: `PUT /reservations-v3/{id}/booking-date` (the real-world booking
  date; `createdAt` stays canonical for Guesty).
- `Reservations::Relocate`: `PUT /reservations-v3/{id}/relocate` (change the listing).
- `Payments::Index`: `GET /payments` — a reservation's payments with `totalPaid`, `balanceDue` and
  `isFullyPaid`.
- `Payments::Record`: `POST /payments/record` — record an offline payment (`shouldBePaidAt`, method
  `RECORDED_CASH` unless given).

## [0.1.0] - 2026-11-08

First release as `guesty-client`, extracted from the Guesty integration Guestit runs in production. The specs are
that integration's provider specs, ported with their recorded VCR cassettes.

### Added

- `Guesty.configure` for credentials per priority lane, the token store, the rate limiter, the slot picker, custom
  field ids and the default currency. No Rails dependency.
- Wire API on the `Guesty` module: `connection`, `do_request` with retries of known Guesty glitches, `with_priority`
  lanes, credential slots (`token_slots`, `pick_slot`), the error helpers `retryable_read?`, `unapplied?` and
  `delivery_unknown?`, and `webhook_key`.
- Rate limits of 10 requests a second, 120 a minute and 5,000 an hour per credential slot.
- `sig/guesty.rbs` declaring the public API.
- Operations, each returning a dry-monads `Result`:
  - `AccessTokens::Upsert`: OAuth client-credentials token, one stored token per slot.
  - Reservations: `Search`, `Show`, `Create`, `Update`, `Recover`, `Approve`, `Decline`, `PreApprove`,
    `Status::Update`, `Status::Cancel`, `Dates::Update`, `Stays::Update`, `Flags::Update`,
    `AccommodationFare::Update`, `CustomFields::Update`, `Payments::Create`.
  - Conversations: `Index`, `Show`, `Search`, `Posts::Index`, `Posts::Since`, `Messages::Reply`,
    `Attachments::Index`, and the `Conversations.channel` and `Reservations.from_conversation` helpers.
  - Reviews: `Reviews::Respond` and `Reservations::Reviews::Index` with extractors for Airbnb, Booking.com and Vrbo.
  - Guests: `Profiles::Create`, `Profiles::Show`, `Profiles::Update`.
  - Homes: `Search`, `Calendars::Show`.
  - `GuestFolio::InvoiceItems::Index` for Airbnb Resolution Center items.
  - Webhooks: `Index`, `Create`, `Update`, `Sync`, `Signatures::Verify` for Svix signatures.
  - Views: `Create`, `Update`.

[Unreleased]: https://github.com/guestitab/guesty-client/compare/v0.2.7...staging
[0.2.7]: https://github.com/guestitab/guesty-client/compare/v0.2.6...v0.2.7
[0.2.6]: https://github.com/guestitab/guesty-client/compare/v0.2.5...v0.2.6
[0.2.5]: https://github.com/guestitab/guesty-client/compare/v0.2.4...v0.2.5
[0.2.4]: https://github.com/guestitab/guesty-client/compare/v0.2.3...v0.2.4
[0.2.3]: https://github.com/guestitab/guesty-client/compare/v0.2.2...v0.2.3
[0.2.2]: https://github.com/guestitab/guesty-client/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/guestitab/guesty-client/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/guestitab/guesty-client/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/guestitab/guesty-client/releases/tag/v0.1.0
