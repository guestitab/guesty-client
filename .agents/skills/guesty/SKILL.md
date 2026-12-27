---
name: guesty
description: "Guesty API behaviour: tokens, priority lanes, reservations, conversations, webhooks, reviews. Load before changing an endpoint, token handling or webhook verification, and before a live Guesty call or a cassette."
---

# Guesty

Guesty is a channel manager: listings, reservations, guest threads and reviews. This gem is its wire client; the host
app maps the results onto its own models.

## Calls and tokens

- The host configures priority lanes with one or more client IDs each. `Guesty.with_priority(:high)` requires
  a configured `:high` lane; the gem never selects it automatically. All lanes must belong to the same account:
  a failed mint can borrow another lane's token.
- Pass `retries: 0` on a non-idempotent `POST`. Faraday excludes POST from transport retries, but
  [Guesty.do_request](../../../lib/guesty/client.rb) independently retries recognized Guesty glitches.
- After a failed write, `Guesty.unapplied?(error)` means it did not land and the host can undo its local claim.
  `Guesty.delivery_unknown?(error)` means it may have landed: the host records that and reconciles.
- A write Guesty rejects can still re-render the money and fire `reservation.updated`, so a host loop retrying a
  rejected write becomes a webhook storm. The host stops retrying on `ApiError#permanent_rejection?`.
- Guesty mints 5 access tokens per client id per UTC day and answers 429 to everything after, until 00:00 UTC
  (`ratelimit-remaining`, `ratelimit-reset`). A 502 from `oauth2/token` still counts, so a mint is never retried on
  one.
  `AccessTokens::Upsert` mints at most once per slot every 10 minutes (`ThrottledError` in between), starting 30
  minutes before expiry; while a slot's mint fails it runs on its stored token or on another slot's valid one, never
  saved under the failing slot.
- Start with the operation specs and cassettes for response shapes. Get approval before live reads, token
  requests, writes or recording: even a GET can trigger a mint. For an authorized probe, reuse an existing
  valid token and limit the read to the relevant resource. Keep credentials, tokens and guest data out of
  output and recordings.
- API docs read as Markdown at `<doc url>.md`; the index is `https://open-api-docs.guesty.com/llms.txt`. Help
  centre articles answer 403 as HTML; read `https://help.guesty.com/api/v2/help_center/en-gb/articles/<id>.json`.
- Webhooks are Svix-signed: `Webhooks::Signatures::Verify` checks a delivery against the account's signing secret
  (`credentials[:webhook_key]`). `Webhooks::Sync` subscribes URLs to a list of events; it writes to the live account.

## Reservations

- The legacy `/reservations` endpoints retire on 2027-03-01, along with the legacy reservation webhooks and the
  legacy guest payment resources (migration guide: https://open-api-docs.guesty.com/docs/reservation-migration,
  read it with `.md` appended); the gem calls only `reservations-v3`. Retrieval: `Reservations::Search`
  (`GET reservations-v3/search`; filters `status`, `confirmation_code`, `listing_id`, `source` or a Range on
  `check_in`/`check_out`/`created_at`; no lastUpdatedAt filter, no `fields:` selection, items keyed by
  `reservationId`), `Reservations::Show` and `Reservations::Index` (`GET reservations-v3` by id, up to 10 ids; stay
  segments and channelMetadata, guest only by `bookerId`, no money: payout and payments come from `Payments::Index`).
  Writes are one endpoint per operation: `Status::Update`, `Status::Cancel`, `Dates::Update`, `Guests::Update`,
  `ConfirmationCode::Update`, `Source::Update`, `BookingDate::Update`, `Relocate`, `CustomFields::Update`. Payments:
  `Payments::Index` (`GET /payments`) and `Payments::Record` (`POST /payments/record`; 503
  PAYMENT_RESERVATION_NOT_READY right after creation is transient). `AccommodationFare::Update` reads the fare from
  `GuestFolio::InvoiceItems::Index` and posts `price-adjustments/manual-total-amount`.
- Status changes go through `Status::Update` or `Status::Cancel` (`canceledBy` GUEST, OWNER or TEAM_MEMBER); a
  canceled reservation refuses a full update with 400.
- A request to book is an Airbnb stay in Guesty status `reserved`; a host's own unpaid direct bookings can sit in
  `reserved` too, so the status alone is no request.
- `reservations-v3/{id}/approve` and `/decline` accept only `reserved`, run asynchronously and answer a repeat with
  400 DUPLICATE. Decline needs a `reason` (Airbnb answers 422 without one); Guesty documents only
  `dates_not_available`.
- An inquiry cannot be declined through Guesty (declining it in Airbnb leaves it `inquiry` in Guesty); the answer is a
  message or `Reservations::PreApprove` (Airbnb only, asynchronous). Alteration requests and special offers have no
  API.
- A custom field is addressed by id. To look one up: `GET accounts/me?fields=_id`, then
  `GET accounts/{id}/custom-fields` (one flat array; `key` holds the label and `displayName` the snake name). Field
  ids differ per account.

## Conversations and messages

- Every reservation has a Guesty conversation (`conversationId`), and one conversation can list several stays
  (`Conversations::Show`). The API creates no conversation and sends to no arbitrary number.
- `reservation.messageReceived` and `reservation.messageSent` carry the thread only as `conversation._id`.
  `messageSent` also fires for the host's own sends, and delivery takes from seconds to 30 minutes, so a poll runs
  beside the webhooks.
- Reservation log posts, including Airbnb alteration requests, are system lines. `guest-folio.updated` carries closed
  Airbnb Resolution Center items through `GuestFolio::InvoiceItems::Index`: negative amounts are refunds and
  positive amounts are guest charges. Airbnb sends only closed resolutions, usually once a day.
- Airbnb's own emails are posts with `sentBy: channel`: `body` holds the email HTML (about 40 KB), `plainTextBody`
  its text. Resolution Center notices carry the request id, reason, amount, status and the
  `airbnb.com/resolutions/<id>` link, the only source for open requests. A request written on airbnb.com also lands
  as a host post with no `from`.
- `Reservations::Resolutions::Index` (`GET airbnb-resolutions-center/reservations/{id}/resolutions`) lists a stay's
  closed Resolution Center requests only, and is empty while they are open. A creation-time range is required.
  `resolutionId` is the id in the `airbnb.com/resolutions/<id>` link, `totalAmountPaid` what was paid and
  `airbnbUpdatedAt` the last change.
- `Conversations::Messages::Reply` sends a message. Module type `platform` lets Guesty pick the booking channel or
  email and echo the one it used.
- SMS: Guesty sends it from a shared number per guest country code. The API sends the whole body; a guest with no
  phone in Guesty gets a 500 `HTTP_UPSTREAM_REQUEST_ERROR` and no post; `module.to` must be an array. A guest's SMS
  reply reaches the thread only when Guesty holds that phone, and its images are dropped.
- Posts carry attachment storage keys; `Conversations::Attachments::Index` trades them for signed URLs that expire
  after about an hour.
- Guesty automations already email and text guests on a new booking and on a cancellation.

## Listings, reviews, saved replies

- `GET reviews`: `startDate` and `endDate` filter on the review's `updatedAt`, newest update first. Airbnb raw reviews
  carry `category_ratings[].review_category_tags`; Booking.com and Vrbo carry none.
- `GET listings/tags` returns tag names only; map tags to listings through the `tags` field of `GET listings`.
  `active` is a filter, so all listings take two passes.
- `GET saved-replies` (`{ count, limit, skip, results }`): `language` reads `en` on every row whatever the text.
- No gem operation reads account custom fields, listing tags or saved replies; a one-off read calls
  `Guesty.do_request`.
