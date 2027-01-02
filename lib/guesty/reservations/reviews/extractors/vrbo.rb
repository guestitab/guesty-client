module Guesty
  module Reservations
    module Reviews
      module Extractors
        class Vrbo < Base
          private

          def extract_text(raw_review)
            {
              public: [
                raw_review.dig(:title, :value),
                raw_review.dig(:body, :value)
              ].compact.reject(&:empty?).join(' ').presence
            }
          end

          def extract_scores(raw_review)
            scores = { rating: Float(raw_review[:starRatingOverall], exception: false) }

            raw_ratings = raw_review[:starRatings]
            return scores unless raw_ratings.is_a?(Array)

            raw_ratings.each do |rating|
              next unless rating.is_a?(Hash)

              category_key = normalize_category(rating[:category].to_s.downcase.to_sym)
              next unless %i[rating checkin location communication cleanliness accuracy value].include?(category_key)

              score = Float(rating[:value], exception: false)
              scores[category_key] ||= score if score
            end

            scores
          end

          def normalize_category(category)
            case category
            when :roomcleanliness then :cleanliness
            when :onlinelisting then :accuracy
            when :overall then :rating
            else
              category
            end
          end
        end
      end
    end
  end
end
