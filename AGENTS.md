# Repository Guidelines

`guesty-client` (module `Guesty`, `require 'guesty'`) is a host-agnostic Ruby client for the Guesty Open API,
extracted from the Guestit core app and published on RubyGems. It has no Rails dependency; the host injects
credentials via `Guesty.configure` and can replace the in-memory token store, rate limiter and first-slot picker.
The [README](README.md) is the public guide and holds the release steps.

## Structure

- `lib/guesty/client.rb` is the module-level wire API: `Guesty.connection`, `Guesty.do_request`, priority/slot
  handling (`with_priority`, `current_slot`, `pick_slot`), response and error classification (`successful_response?`,
  `retryable_read?`, `unapplied?`, `delivery_unknown?`). `lib/guesty/rate_limiter_middleware.rb` is Faraday
  middleware; the throttling policy lives in the injected `Guesty.config.rate_limiter` (`Guesty::MemoryRateLimiter`
  by default). In `lib/guesty/operation.rb`, `#call` returns a Result; `#call!` raises the failure or returns the
  `Success`. Use `#call!(...).value!` to unwrap it.
- One operation per file in `lib/guesty/<resource>/<action>.rb`, namespaced `Guesty::<Resource>::<Action>`. The
  public API is declared in `sig/guesty.rbs`.

## Boundary

- Payload to domain mappers stay in the host: they translate domain statuses, channels and currencies, which is
  host vocabulary. The gem speaks wire vocabulary only.
- Token persistence stays in the host, behind the injected `token_store`.
- Error reporting stays in the host: an operation returns `Failure(error)`; the host's operation wrapper decides
  what to report.

## Commands

- `bundle exec rake` runs the specs (offline, VCR-backed) and rubocop. `bundle exec rubocop -A` autocorrects: review
  every change.

## Coding style

- Operations: `Guesty::<Resource>::<Action>`, `include Guesty::Operation`, `def call(...)`, return
  `Dry::Monads::Result`, invoke with a fresh instance (`Op.new.call(...)` / `Op.new.call!(...)`).
- Validate arguments before any network call (e.g. `argument! reservation_id: :required if reservation_id.blank?`).
- Send each request with the private `request(method, path, params, **options)`: it returns the parsed body and
  raises a rejection's `ApiError`, which `#call` returns as the `Failure`. Wrap the value in `Success(...)`.
- Keep all HTTP and response normalization in `Guesty`'s module functions and the operations; never leak wire
  decisions past the operation boundary.
- No `Rails`, no app constants: the gem stays framework-free (host injects config). ActiveSupport core extensions
  are fine.
- Load the `guesty` skill before changing endpoints, retries, webhooks or token handling, making live calls or
  recording cassettes.

## Testing

- Stack: RSpec + VCR + WebMock. Specs run offline against recorded cassettes in `spec/fixtures/cassettes`.
- [spec_helper](spec/spec_helper.rb) seeds fake credentials and unexpired test tokens for the default lane.
  For login failures, use an empty store so another slot cannot supply a fallback token.
  `[GUESTY_DEFAULT_0_CLIENT_ID]` and similar strings are cassette placeholders. The VCR filters only match
  test client IDs and secrets; scrub live credentials, tokens, guest names and contact details before committing.
- Mirror the source tree: `spec/guesty/<resource>/<action>_spec.rb`.

## Commits and pull requests

- Commits: short, imperative subject with a conventional prefix: `feat:`, `fix:`, `chore:`,
  `dev:`, `misc:`, `test:`, `docs:`. Use scoped subjects when useful (e.g., `feat(reservations): …`).
- PR titles and bodies follow the `coexist` skill (github.com/Paul-Bob/coexist). `bundle exec rake` passes before review.
- `staging` is the default branch; `production` tracks released gems.
