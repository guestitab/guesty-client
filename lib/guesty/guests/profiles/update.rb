module Guesty
  module Guests
    module Profiles
      class Update
        include Guesty::Operation

        # @rbs (guest_id: ::String, attributes: ::Hash[::Symbol, untyped]) -> Dry::Monads::Result[::Hash[::Symbol, untyped]]
        def call(guest_id:, attributes:)
          argument! guest_id: :required if guest_id.blank?
          argument! attributes: :required, fatal: true if attributes.blank?

          Success(request(:put, "guests-crud/#{guest_id}", prepare_tags(guest_id, attributes)))
        end

        private

        # Guesty has no per-tag action, so the whole tag list is read and replaced.
        def prepare_tags(guest_id, attributes)
          tags_to_add = attributes[:addTags] || []
          tags_to_remove = attributes[:removeTags] || []
          payload = attributes.except(:addTags, :removeTags)

          return payload if tags_to_add.blank? && tags_to_remove.blank?

          current_profile = Show.new.call!(guest_id:, fields: ['tags']).value!
          current_tags = current_profile[:tags] || []

          payload.merge(tags: (current_tags | tags_to_add) - tags_to_remove)
        end
      end
    end
  end
end
