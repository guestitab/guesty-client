module Guesty
  module Homes
    module Calendars
      class Update
        include Guesty::Operation

        STATUSES = %w[available unavailable].freeze #: ::Array[::String]

        # @rbs (home_id: ::String, start_date: ::Date, end_date: ::Date, status: ::String, ?note: ::String?) -> Dry::Monads::Result[untyped]
        def call(home_id:, start_date:, end_date:, status:, note: nil)
          argument! home_id: :required if home_id.blank?
          argument! status: :invalid unless STATUSES.include?(status)
          argument! end_date: :invalid if end_date.to_date < start_date.to_date

          payload = {
            startDate: start_date.to_date.iso8601,
            endDate: end_date.to_date.iso8601,
            status:
          }
          payload[:note] = note unless note.nil?

          Success(request(:put, "availability-pricing/api/calendar/listings/#{home_id}", payload))
        end
      end
    end
  end
end
