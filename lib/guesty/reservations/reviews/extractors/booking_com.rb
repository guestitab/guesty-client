module Guesty
  module Reservations
    module Reviews
      module Extractors
        class BookingCom < Base
          private

          def extract_text(raw_review)
            {
              public: [
                raw_review.dig(:content, :headline),
                raw_review.dig(:content, :positive),
                raw_review.dig(:content, :negative)
              ].compact_blank.join(' ').presence
            }
          end

          def extract_scores(raw_review)
            scoring = raw_review[:scoring] || {}
            scores = { rating: stars(scoring[:review_score]) }

            scoring.slice(:facilities, :comfort, :staff, :value, :clean, :location).each do |category, value|
              score = stars(value)
              scores[category == :clean ? :cleanliness : category] = score if score
            end

            scores
          end

          def stars(value)
            score = Float(value, exception: false)
            (score / 2).round(2) if score
          end
        end
      end
    end
  end
end
