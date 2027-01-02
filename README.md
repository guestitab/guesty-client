# guesty-client

A Ruby client for the [Guesty Open API](https://open-api-docs.guesty.com/). Each endpoint is one operation class that
returns a [dry-monads](https://dry-rb.org/gems/dry-monads/) `Result`. The gem handles OAuth tokens, rate limits,
retries and webhook signatures without requiring Rails. Your app supplies credentials and maps Guesty responses
to its own models. Token storage and rate limiting default to in-memory implementations.

[Guestit](https://guestit.se) built it and runs it in production.

Requires Ruby 4.0 or later.

## Installation

```ruby
# Gemfile
gem 'guesty-client'
```

Run `bundle install`. If your app does not use `Bundler.require`, load the client with `require 'guesty'`.

## Configuration

Configure the client at boot. One credential pair is enough for API calls. Add a separate lane only if you
use [priorities](#priority-lanes-and-slots), and set the signing secret only for [webhooks](#webhooks).

```ruby
Guesty.configure do |config|
  config.credentials = {
    default: [
      { client_id: ENV.fetch('GUESTY_CLIENT_ID'), secret: ENV.fetch('GUESTY_CLIENT_SECRET') }
    ]
  }
end
```

| Setting | Default | What it does |
| --- | --- | --- |
| `credentials` | `{}` | Client credentials per priority lane, plus the webhook signing key. |
| `token_store` | `Guesty::MemoryTokenStore` | Holds one access token per credential slot. |
| `rate_limiter` | `Guesty::MemoryRateLimiter` | Counts requests per slot and window. |
| `slot_picker` | first slot | `->(slots, priority) { slot }`, called when a lane has several credentials. |
| `default_currency` | `nil` | When set, `Homes::Calendars::Show` refuses a calendar priced in another currency. |
| `base_url` | `https://open-api.guesty.com/v1/` | API root. |

### Access tokens

Guesty allows five token requests per client ID per UTC day. Even a 502 counts; exhausting the quota can
block API calls until midnight UTC. The gem starts refreshing 30 minutes before expiry and limits token
requests to one per slot every 10 minutes. If a refresh fails, it can reuse a still-valid token or borrow one
from another slot, even in another lane. Use credentials for the **same account** across lanes.

The default store loses tokens on restart. For multiple processes or frequent restarts, share both the store
and the limiter. Set `config.token_store` to an object matching [MemoryTokenStore](lib/guesty/memory_token_store.rb):

- `read(slot_key)` returns an unexpired token or `nil`.
- `save(slot_key:, access_token:, expires_at:)` persists and returns the token.

Both methods must return token objects exposing `access_token` **and** `expires_at` when a token is available.
Keep tokens until expiry, including during the refresh window.

### Rate limits

Every request passes three windows per credential slot: 10 a second, 120 a minute and 5,000 an hour. The limiter
raises `Guesty::ThrottledError` when a window is full, and the request is never sent. The memory limiter counts per
process. For a shared limiter, set `config.rate_limiter` to an object implementing
`throttle!(key:, threshold:, interval:)`. Count by key and raise
`Guesty::ThrottledError.new(key:, threshold:, interval:, retry_after:)` when the threshold is exceeded.
The same interface limits token requests. See [MemoryRateLimiter](lib/guesty/memory_rate_limiter.rb).

### Priority lanes and slots

Requests use `:default` unless wrapped in `Guesty.with_priority`. To reserve a separate slot for
user-triggered calls, add `:high` to the boot configuration before using it:

```ruby
Guesty.configure do |config|
  config.credentials[:high] = [
    { client_id: ENV.fetch('GUESTY_HIGH_CLIENT_ID'), secret: ENV.fetch('GUESTY_HIGH_CLIENT_SECRET') }
  ]
end

Guesty.with_priority(:high) do
  Guesty::Reservations::Show.new.call(reservation_id: ENV.fetch('GUESTY_RESERVATION_ID'))
end
```

One credential uses the lane name as its store key (`"default"`). Several credentials use indexed keys
(`"default_0"`, `"default_1"`, …). Each has its own token and rate limits. The default `slot_picker` always
chooses the first slot; supply a picker to distribute requests. Slot keys depend on order, not client ID.

## Usage

Operations live under `Guesty::<Resource>::<Action>`. Build a fresh instance for every call:

```ruby
result = Guesty::Reservations::Show.new.call(reservation_id: ENV.fetch('GUESTY_RESERVATION_ID'))

if result.success?
  result.value!   # => { _id: ..., status: 'confirmed', bookerId: ..., stay: [...], ... }
else
  result.failure  # => a Guesty::Error or a Faraday::Error
end
```

`call` returns `Success(value)` or `Failure(error)`. `call!` raises the underlying error on failure but still
returns a `Success` on success. Use `call!.value!` to get the value directly.

If you have a confirmation code instead of an ID, search first:

```ruby
page = Guesty::Reservations::Search.new.call!(
  attributes: { confirmation_code: ENV.fetch('GUESTY_CONFIRMATION_CODE') }
).value!
reservation_ids = page.fetch(:results).map { |row| row.fetch(:reservationId) }
```

Search rows use `:reservationId`, while `Show` returns `:_id`. A v3 reservation does not embed the guest
profile or payout. Use `Guests::Profiles::Show` with `guest_id:` from `:bookerId` and `Payments::Index` with
`reservation_id:` for those details.

The gem covers reservations (search, create, update, approve, decline, cancel, payments, custom fields, reviews),
conversations and messages, guest profiles, listings and calendars, guest folio items, review responses, webhooks and
saved views. See the [changelog](CHANGELOG.md) for release history.

### Errors

| Class | Raised when |
| --- | --- |
| `Guesty::ArgumentError` | The arguments are unusable. Raised before any request. |
| `Guesty::ApiError` | Guesty answered with an error, including one tunnelled through an HTTP 200. `#status` and `#raw_body` hold the details. |
| `Guesty::ThrottledError` | The rate limiter refused the request. Nothing was sent. |
| `Guesty::Error` | The parent of the three above, also raised for refusals inside an operation. |

Some operations set `error.fatal` explicitly, for example when `Reservations::Show` cannot find a reservation.
For API refusals, use `Guesty::ApiError#permanent_rejection?` rather than relying on `fatal`.

### Retries

The HTTP middleware retries 429, timeouts and connection failures on idempotent methods and PATCH, not POST.
Separately, `Guesty.do_request` retries recognized Guesty glitches up to three times by default. Non-idempotent
operations such as reservation creation pass `retries: 0` to disable those retries. Classify a failure before retrying:

```ruby
Guesty.unapplied?(error)        # this attempt did not land; this includes permanent refusals
Guesty.delivery_unknown?(error) # it may have taken, so read back before retrying
Guesty.retryable_read?(error)   # a read failed for a reason a retry can fix
```

A local throttle blocks only that attempt. Check for earlier attempts or completed steps before undoing
a claim or sending a write again.

### Webhooks

Guesty sends webhooks through Svix. At boot, add the account's signing secret to the existing credentials:

```ruby
Guesty.configure do |config|
  config.credentials[:webhook_key] = ENV.fetch('GUESTY_WEBHOOK_KEY')
end
```

Pass the **unmodified** body and headers (`svix-id`, `svix-timestamp`, `svix-signature`) to the verifier
before processing the event. For example, in a Rails controller action:

```ruby
verification = Guesty::Webhooks::Signatures::Verify.new.call(payload: request.raw_post, headers: request.headers)
return head(:unauthorized) if verification.failure?
```

A missing key, missing headers, a timestamp more than five minutes off or a signature mismatch fails verification.
Verification runs locally. `Guesty::Webhooks::Sync.new.call(urls:, events:)` **changes subscriptions** on the
account: it creates missing webhooks, updates changed event sets and groups URLs by `:created`, `:updated` and
`:unchanged`.

## Type signatures

The gem ships RBS for its public API in [sig/guesty.rbs](sig/guesty.rbs). `rbs collection install` picks it up from your
`Gemfile.lock`, so Steep sees it with no extra setup.

## Development

```sh
bundle install
bundle exec rake        # specs and RuboCop
bundle exec rspec       # specs only
bundle exec rubocop -A  # autocorrect; review every change
```

From the gem checkout, `bundle exec rspec spec/guesty/access_tokens/upsert_spec.rb` exercises token minting
and fallback offline with VCR and WebMock. The [spec setup](spec/spec_helper.rb) seeds fake credentials
and tokens. Recording a new cassette needs authorization and live credentials. Scrub credentials, tokens,
guest names and contact details before committing.

## Releasing

1. Bump `Guesty::VERSION` in `lib/guesty/version.rb` and move the `Unreleased` notes in `CHANGELOG.md` under the new
   version.
2. Commit on `staging` and run `bundle exec rake`.
3. Run `gem signin` once per machine. The gem requires MFA, so every push asks for a one-time code.
4. Run `bundle exec rake release`. It builds `pkg/guesty-client-<version>.gem`, tags `v<version>`, pushes the branch
   and the tag, and pushes the gem to RubyGems.
5. Fast-forward `production` to the release tag.

## License

MIT. See [LICENSE](LICENSE).
