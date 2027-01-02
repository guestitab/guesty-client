module Guesty
  module Reservations
    module Reviews
      module Extractors
        class Airbnb < Base
          POSITIVE_TAG = 'GUEST_REVIEW_HOST_POSITIVE_'.freeze #: ::String
          NEGATIVE_TAG = 'GUEST_REVIEW_HOST_NEGATIVE_'.freeze #: ::String

          private

          # @rbs (::Hash[::Symbol, untyped] raw_review) -> ::Hash[::Symbol, untyped]
          def extract(raw_review)
            codes = tag_codes(raw_review)

            {
              **super,
              positive_tags: tags(codes, POSITIVE_TAG),
              negative_tags: tags(codes, NEGATIVE_TAG),
              other_tags: codes.reject { it.start_with?(POSITIVE_TAG, NEGATIVE_TAG) }.map(&:downcase)
            }
          end

          def extract_text(raw_review)
            text = { public: raw_review[:public_review].presence }
            text[:private] = raw_review[:private_feedback] if raw_review[:private_feedback].present?
            text
          end

          def extract_scores(raw_review)
            scores = { rating: Float(raw_review[:overall_rating], exception: false) }

            categories(raw_review).each do |entry|
              category = entry[:category].to_s.downcase.to_sym
              next unless %i[accuracy checkin cleanliness communication location value].include?(category)

              score = Float(entry[:rating], exception: false)
              scores[category] = score if score
            end

            scores
          end

          def categories(raw_review)
            ratings = raw_review[:category_ratings]
            ratings.is_a?(Array) ? ratings.grep(Hash) : []
          end

          # @rbs (::Hash[::Symbol, untyped] raw_review) -> ::Array[::String]
          def tag_codes(raw_review)
            categories(raw_review).flat_map { it[:review_category_tags] }.grep(String)
          end

          # @rbs (::Array[::String] codes, ::String prefix) -> ::Array[::String]
          def tags(codes, prefix)
            codes.select { it.start_with?(prefix) }.map { it.delete_prefix(prefix).downcase }
          end
        end
      end
    end
  end
end
